using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Media;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

/// <summary>
/// Two heat tests side by side: run A (green) and run B (blue) are picked from drop-downs over this PC's runs and
/// the online rankings that have the same threading as the runs it was opened with; then how much of its speed each kept, both
/// curves each against its own starting speed over its whole length, and the tiles. Only numbers without units are compared: one
/// platform's work per second means nothing next to another's, so raw speeds never stand side by side.
/// </summary>
public sealed class RunComparison : Grid
{
    private readonly int threading;
    private readonly PendingTestResult? preA, preB;
    private readonly List<PendingTestResult> local;
    private List<PendingTestResult> online;
    private List<PendingTestResult> runs = [];
    private PendingTestResult? a, b;
    private readonly Dictionary<int, List<DeviceHammerStamp>> stamps = [];
    private readonly HashSet<int> asked = [], inFlight = [], failed = [];
    private readonly Action close;
    private readonly ContentControl body = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch };

    private static Color ColorA => BenchmarkCompareView.ColorA;
    private static Color ColorB => BenchmarkCompareView.ColorB;

    /// <param name="known">The online rankings as the page already has them (fetched again only when empty).</param>
    public RunComparison(PendingTestResult? runA, PendingTestResult? runB, IEnumerable<HammerDto> known, Action close)
    {
        preA = a = runA;
        preB = b = runB;
        this.close = close;
        threading = (runA?.TestThreadingType ?? runB?.TestThreadingType) ?? 1;
        local = PendingResultStore.Shared.Results.ToList();
        online = known.Select(e => StressBoard.ToPending(e)).ToList();
        Children.Add(body);
        Show();
        if (online.Count == 0 && NetworkMonitor.Shared.IsConnected) _ = LoadOnline();
    }

    private async Task LoadOnline()
    {
        try { online = (await Api.FetchLeaderboard()).Select(e => StressBoard.ToPending(e)).ToList(); }
        catch (Exception) { return; }   // offline: this PC's runs and the ones it was opened with are still there
        Show();
    }

    /// <summary>A run with its curve: an online run's stamps come from the server, once, the first time it is picked.</summary>
    private PendingTestResult Resolved(PendingTestResult r)
    {
        if (r.Stamps.Count > 0 || r.SessionId <= 0) return r;
        if (stamps.TryGetValue(r.SessionId, out var s)) return r with { Stamps = s };
        if (asked.Add(r.SessionId)) { inFlight.Add(r.SessionId); _ = Fetch(r.SessionId); }
        return r;
    }

    private async Task Fetch(int id)
    {
        try { stamps[id] = await Api.FetchStamps(id); failed.Remove(id); } catch (Exception) { failed.Add(id); }
        inFlight.Remove(id);
        Show();
    }

    /// <summary>An online run whose curve hasn't arrived: nothing can be said about it yet (no numbers are made up for it).</summary>
    private bool Waiting(PendingTestResult r) => r.SessionId > 0 && r.Stamps.Count == 0 && !stamps.ContainsKey(r.SessionId);

    private static string Threads(int threading) => threading == 0 ? "one core" : "all cores";

    /// <summary>A run's curve: each stamp as % of the median of its own first 5 seconds, at most 240 points over its whole length.</summary>
    private static List<(double Sec, double Pct)> Curve(PendingTestResult r) =>
        StressCurve.Downsample(StressCurve.OfFirstSeconds(r.Stamps.Select(s => (s.ElapsedMs, s.Score)).ToList()), 240)
            .Select(p => (p.Seconds, p.Percent)).ToList();

    private static int? Slowdown(PendingTestResult r) => StressSlowdown.FirstSec(r.Stamps.Select(s => (s.ElapsedMs, (double)s.Score)).ToList());

    /// <summary>The seconds a run's stamps cover.</summary>
    private static double Covered(PendingTestResult r) => r.Stamps.Count > 0 ? r.Stamps[^1].ElapsedMs / 1000.0 : 0;

    private static int Minutes(PendingTestResult r) => StressCurve.Minutes(r.TestDurationType);

    private void Show()
    {
        var all = local.Concat(online).Where(r => (r.TestThreadingType ?? 1) == threading).ToList();
        if (preA != null && !all.Any(r => StressBoard.Same(r, preA))) all.Insert(0, preA);
        if (preB != null && !all.Any(r => StressBoard.Same(r, preB))) all.Insert(0, preB);
        runs = all;
        var header = D.Header(Icons.Close, "Close", close, "Compare heat tests");
        if (runs.Count == 0) { body.Content = D.Column(Ui.VStack(20, header, Empty()), 860); return; }
        a ??= runs[0];
        b ??= runs.Count > 1 ? runs[1] : runs[0];

        var runA = Resolved(a);
        var runB = Resolved(b);
        bool same = CompareWords.SameModel(runA.Name, runB.Name);
        var pickers = Pair(Selector(same ? "This run" : "Run A", ColorA, a, r => { a = r; Show(); }),
            Selector(same ? "That run" : "Run B", ColorB, b, r => { b = r; Show(); }));
        var col = Ui.VStack(20, header, D.Body($"Runs on {Threads(threading)} can be compared with each other.", align: TextAlignment.Center), pickers);
        if (Waiting(runA) || Waiting(runB))
        {
            bool lost = (Waiting(runA) && failed.Contains(runA.SessionId)) || (Waiting(runB) && failed.Contains(runB.SessionId));
            col.Children.Add(lost
                ? Ui.VStack(10, D.Body("Couldn't load that run's curve.", 15, D.Amber),
                    D.Small("Try again", () => { failed.Clear(); asked.Clear(); Show(); }).Align(HorizontalAlignment.Left))
                : D.Row(10, new Spinner(D.Mint, 22), D.Body("Loading both runs…")));
            body.Content = D.Column(col, 860);
            return;
        }

        col.Children.Add(D.H1(CompareWords.StressHeadline(runA.Name, runA.FinalStability, runB.Name, runB.FinalStability, same), 26).Pad(4, 0));

        // both curves, each against its own start, over the longer run's minutes
        var curveA = Curve(runA);
        var curveB = Curve(runB);
        int minutes = Math.Max(Minutes(runA), Minutes(runB));
        var chart = new SpeedChart([new CurveLine(curveA, ColorA, Slowdown(runA)), new CurveLine(curveB, ColorB, Slowdown(runB))], minutes) { Height = 240 };
        string NameOf(PendingTestResult r, bool isA) => same ? (isA ? "This run" : "That run") : r.Name;
        var legend = new WrapPanel();
        foreach (var (r, c, isA) in new[] { (runA, ColorA, true), (runB, ColorB, false) })
            legend.Children.Add(D.Row(6, D.Dot(c, 9), D.Caption(NameOf(r, isA))).Also(x => x.Margin = new Thickness(0, 0, 18, 4)));
        legend.Children.Add(D.Caption("Shown as % of each run's own starting speed").Also(x => x.Margin = new Thickness(0, 0, 0, 4)));
        var chartCol = Ui.VStack(12, chart, legend);
        // a run whose stored curve stops early (its app sent only part of it) is drawn as far as it goes, and said so
        foreach (var (r, isA) in new[] { (runA, true), (runB, false) })
            if (r.Stamps.Count > 0 && Covered(r) < Minutes(r) * 60 * 0.9)
                chartCol.Children.Add(D.Caption($"{NameOf(r, isA)}'s curve covers only its first {StressSlowdown.Clock((int)Covered(r))} of {Minutes(r)} min.", 14, D.Amber));
        col.Children.Add(D.Card(chartCol));

        // the tiles: stability, the first slowdown, the length (Windows and the board keep no temperatures, so no "hottest")
        string Slow(PendingTestResult r) => Slowdown(r) is { } s ? StressSlowdown.Clock(s) : Covered(r) >= 70 ? "None" : "—";
        var tiles = new UniformGrid { Columns = 3 };
        tiles.Children.Add(Tile("Speed kept", $"{runA.FinalStability.F(1)}%", $"{runB.FinalStability.F(1)}%").Pad(0, 0, 6, 0));
        tiles.Children.Add(Tile("First slowdown", Slow(runA), Slow(runB)).Pad(6, 0, 6, 0));
        tiles.Children.Add(Tile("Length", $"{Minutes(runA)} min", $"{Minutes(runB)} min").Pad(6, 0, 0, 0));
        col.Children.Add(tiles);
        col.Children.Add(D.Caption("Speed kept: average speed ÷ starting speed. First slowdown: minutes and seconds in, when it stayed below 90% of its first minute for 10 s.", align: TextAlignment.Center));
        col.Children.Add(Ui.HStack(12, D.Secondary("Swap sides", () => { (a, b) = (b, a); Show(); }, height: 60).Grow(), D.Primary("Close", close).Grow()));
        body.Content = D.Column(col, 860);
    }

    /// <summary>One measure for both runs, side by side: A's value by a green dot, B's by a blue one.</summary>
    private static FrameworkElement Tile(string label, string va, string vb)
    {
        FrameworkElement V(string v, Color c) => D.Row(8, D.Dot(c, 9), D.Mono(v, 20, D.Ink0, Forge.W.Bold));
        return D.Card(Ui.VStack(8, D.Eyebrow(label, D.Ink1), V(va, ColorA), V(vb, ColorB)), 18, radius: 22);
    }

    private static Grid Pair(UIElement left, UIElement right)
    {
        var g = new Grid();
        g.ColumnDefinitions.Add(new ColumnDefinition());
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(12) });
        g.ColumnDefinitions.Add(new ColumnDefinition());
        Grid.SetColumn(right, 2);
        g.Children.Add(left);
        g.Children.Add(right);
        return g;
    }

    private FrameworkElement Empty() => D.Card(Ui.VStack(10, D.Title("No runs to compare yet"),
        D.Body($"Runs on {Threads(threading)} are compared only with runs on {Threads(threading)}. Run a heat test, or pick runs on the Stays fast rankings."),
        D.Small("Close", close).Align(HorizontalAlignment.Left)));

    /// <summary>One side's card: its dot and label, and a drop-down over every run that can be compared (this PC's, then the online rankings).</summary>
    private Grid Selector(string label, Color accent, PendingTestResult current, Action<PendingTestResult> choose)
    {
        var head = D.Row(8, D.Dot(accent, 10), D.Mono(label, 14, accent, Forge.W.Bold),
            inFlight.Contains(current.SessionId) ? new Spinner(accent, 18) : null);

        var line = D.Row(8, Ui.VStack(2, D.Title(current.Name, 16),
            D.Caption($"{(current.SessionId > 0 ? "On the rankings" : "On this PC")} · {StressCurve.Minutes(current.TestDurationType)} min · {current.FinalStability.F(1)}%")).Grow(),
            Icons.Of(Icons.ChevronDown, D.Ink1, 16, 2.2));

        var items = Ui.VStack(0);
        var scroller = new ScrollViewer
        {
            Content = items, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled,
            MaxHeight = 340, Focusable = false,
        };
        // a white panel on its shadow; the popup is bigger than it by the room the shadow needs
        var menu = new SoftBorder
        {
            Child = scroller, Background = D.Surface.Brush(), CornerRadius = new CornerRadius(22), Padding = new Thickness(6), Soft = Soft.Lifted,
            Margin = new Thickness(26, 8, 26, 40),
        };
        var popup = new Popup
        {
            Child = menu, Placement = PlacementMode.Bottom, StaysOpen = false, AllowsTransparency = true, PopupAnimation = PopupAnimation.Fade, HorizontalOffset = -26,
        };
        var lazy = new LazyRows(scroller, items);
        long closedAt = 0;
        // a click on the button while the menu is open closes it (the popup takes that mouse-down): it must not open again on the click
        var trigger = Ui.Button(line, () => { if (Environment.TickCount64 - closedAt > 250) popup.IsOpen = true; }, D.Interact, 18, 14, 10);
        trigger.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        popup.PlacementTarget = trigger;

        FrameworkElement Item(int i)
        {
            var r = runs[i];
            bool on = StressBoard.Same(r, current);
            var text = Ui.VStack(2, D.Title(r.Name, 15, on ? accent : D.Ink0),
                D.Caption($"{(r.SessionId > 0 ? "On the rankings" : "On this PC")} · {StressCurve.Minutes(r.TestDurationType)} min · kept {r.FinalStability.F(1)}%"));
            var button = Ui.Button(text, () => { popup.IsOpen = false; choose(r); }, on ? D.Tint(accent) : Colors.Transparent, 16, 12, 8);
            button.HorizontalContentAlignment = HorizontalAlignment.Stretch;
            return button;
        }
        popup.Opened += (_, _) =>
        {
            menu.Width = Math.Max(280, trigger.ActualWidth);
            items.Children.Clear();
            lazy.Fill(runs.Count, Item);
        };
        popup.Closed += (_, _) => closedAt = Environment.TickCount64;

        var g = new Grid();
        g.Children.Add(D.Card(Ui.VStack(10, head, trigger), 18));
        g.Children.Add(popup);
        return g;
    }
}
