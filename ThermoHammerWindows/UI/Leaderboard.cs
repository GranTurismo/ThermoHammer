using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// RANKINGS (Rankings.dc.html) — one list, two ways to read it: Speed (each
// model's best verified score) or Stays fast (how much of its speed a heat test
// kept). Under the switch, where this PC stands ("Your Surface #14 of 86 · Top
// 16%") and a short list: the top few, a "···" gap and this PC's row with its
// neighbour, each with a score bar. "Show all" opens the full list; the platform
// chips, "Same chip as mine", the search and the heat test's own filters sit in
// one quiet Filter control. A row opens the run's details; Compare, Take the
// challenge, the runs waiting to be sent and the way into My PC stay where they were.
// ─────────────────────────────────────────────────────────────────────────────

/// <summary>The Rankings tab: the benchmark board (Speed, the default) or the stress test board (Stays fast), filtered by platform and chip.</summary>
public sealed class LeaderboardTab : Grid
{
    private int board;
    private int? platform;                       // null: every platform
    private bool sameChip, filterOpen;
    private readonly ContentControl tabs = new(), filterRow = new(), panel = new(), body = new();
    private readonly TextBlock subtitle = Ui.Text("", 15, D.Ink1, ui: true, wrap: true);
    private readonly ScrollViewer scroll;
    private readonly Grid popup = new();
    private readonly ContentControl floatBar = new() { VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(24, 16, 24, 20) };
    private readonly BenchmarkBoard benchmark;
    private readonly StressBoard stress;
    private readonly (FrameworkElement view, TextBox box) searchBenchmark, searchStress;
    // the Filter control's panels, one per board, built once (their search box and the heat test's chips are single elements); only the chips are rebuilt
    private readonly ContentControl chipsBenchmark = new(), chipsStress = new();
    private readonly FrameworkElement panelBenchmark, panelStress;

    /// <summary>[onChallenge]: a run's Take the challenge set it as the challenge — back to Home, where its card is.</summary>
    public LeaderboardTab(Action? onChallenge = null)
    {
        scroll = Ui.Scroll(new Grid());
        benchmark = new BenchmarkBoard(scroll, popup, onChallenge, ShowFilter);
        stress = new StressBoard(scroll, popup, floatBar, ShowFilter);
        searchBenchmark = Search("Search a model, chip or GPU", q => { benchmark.Query = q; ShowFilter(); });
        searchStress = Search("Search a model, maker or Windows version", q => { stress.Query = q; ShowFilter(); });
        panelBenchmark = D.Card(Ui.VStack(14, D.Eyebrow("Platform"), chipsBenchmark, searchBenchmark.view));
        panelStress = D.Card(Ui.VStack(14, D.Eyebrow("Platform"), chipsStress, Ui.VStack(8, D.Eyebrow("Heat test"), stress.Filters), searchStress.view));
        var reload = D.Icon("↻", "Reload the rankings", () => { if (board == 0) benchmark.Reload(); else stress.Reload(); }, 18, D.Ink1);
        var page = Ui.VStack(16, D.Row(8, D.H1("Rankings").Grow(), reload), subtitle, tabs, filterRow, panel, body);
        scroll.Content = D.Column(page, 640, padH: 24, padTop: 28, padBottom: 40);
        Children.Add(scroll);
        Children.Add(floatBar);
        Children.Add(popup);
        Show(0);
    }

    public void Appeared() { if (board == 0) benchmark.LoadIfEmpty(); else stress.LoadIfEmpty(); }

    /// <summary>The stress test board (the stress result's Compare, the runs waiting to be sent).</summary>
    public void ShowStress() { if (board != 1) Show(1); }

    /// <summary>The server's OsPlatform as the boards' chips and empty states call it; null is every platform.</summary>
    public static string PlatformName(int? p) => p switch { 1 => "iOS", 2 => "Android", 3 => "macOS", 4 => "Windows", _ => "All" };

    /// <summary>This PC's chip as the boards write it (what a run of this PC uploads as its socModel).</summary>
    public static string MyChip => DeviceInfo.ShortCpu(DeviceInfo.CpuName);

    public static bool SameChip(string? soc) => !string.IsNullOrWhiteSpace(soc) && string.Equals(soc.Trim(), MyChip.Trim(), StringComparison.OrdinalIgnoreCase);

    private void Show(int i)
    {
        board = i;
        if (i == 0) stress.Hidden(); else benchmark.Hidden();
        tabs.Content = D.Segmented([(0, "Speed"), (1, "Stays fast")], board, Show);
        body.Content = board == 0 ? benchmark : stress;
        floatBar.Visibility = board == 1 ? Visibility.Visible : Visibility.Collapsed;
        subtitle.Text = board == 0
            ? "Best score of each model, from real tests."
            : "How much of its starting speed each run kept in the heat test. Pick two to compare them.";
        ShowFilter();
        scroll.ScrollToTop();
        Appeared();
    }

    /// <summary>How many filters are on: the platform, the chip, the search and the heat test's own.</summary>
    private int ActiveFilters => (platform != null ? 1 : 0) + (sameChip ? 1 : 0) + (board == 0 ? benchmark.ActiveFilters : stress.ActiveFilters);

    /// <summary>
    /// The Filter control: one quiet button (with how many filters are on) that opens what the boards used to show up front — the platform
    /// chips, Same chip as mine, the heat test's chips and the search.
    /// </summary>
    private void ShowFilter()
    {
        int active = ActiveFilters;
        var color = active > 0 ? D.Teal : D.Ink1;
        var head = D.Row(10, Icons.Of(Icons.Filter, color, 20, 2), Ui.Text("Filter", 15, color, Forge.W.Bold, ui: true),
            active > 0 ? D.Badge($"{active} on", D.Teal) : null, Ui.Spacer(), Icons.Of(filterOpen ? Icons.ChevronUp : Icons.ChevronDown, D.Ink2, 18, 2));
        var toggle = Ui.Button(head, () => { filterOpen = !filterOpen; ShowFilter(); }, D.Surface, 14, 14, 8, stroke: D.Hair);
        toggle.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        toggle.MinHeight = 44;
        System.Windows.Automation.AutomationProperties.SetName(toggle,
            $"Filter, {(active == 0 ? "none on" : active + " on")}, {(filterOpen ? "open" : "closed")}");
        filterRow.Content = toggle;
        if (!filterOpen) { panel.Content = null; return; }
        (board == 0 ? chipsBenchmark : chipsStress).Content = Chips();
        panel.Content = board == 0 ? panelBenchmark : panelStress;
    }

    /// <summary>All, then the platforms the boards had as tabs, and Same chip as mine.</summary>
    private FrameworkElement Chips()
    {
        var row = new WrapPanel();
        void Add(Button b) { b.Margin = new Thickness(0, 0, 8, 8); row.Children.Add(b); }
        foreach (int? p in new int?[] { null, 4, 3, 2, 1 })
        {
            int? pp = p;
            Add(D.FilterChip(p == null ? "All" : PlatformName(p), platform == p, () => PickPlatform(pp)));
        }
        if (MyChip.Length > 0) Add(D.FilterChip("Same chip as mine", sameChip, () => { sameChip = !sameChip; benchmark.SameChip = sameChip; stress.SameChip = sameChip; ShowFilter(); }));
        return row;
    }

    private void PickPlatform(int? p)
    {
        platform = p;
        benchmark.Platform = p;
        stress.Platform = p;
        ShowFilter();
    }

    /// <summary>A spinner with its caption under it: what a detail shows while its numbers come from the server.</summary>
    internal static FrameworkElement Loading(string caption, double pad = 60) =>
        Ui.VStack(12, new Spinner(D.Teal).Align(HorizontalAlignment.Center), D.Caption(caption, 13, D.Ink2).Align(HorizontalAlignment.Center)).Pad(pad);

    /// <summary>A failed or empty load: what happened, and Try again when it can help.</summary>
    internal static FrameworkElement Problem(string text, Action? retry) => Ui.VStack(12,
        D.Body(text, 15, retry != null ? D.EmberText : D.Ink1).Also(t => t.TextAlignment = TextAlignment.Center),
        retry != null ? D.Small("Try again", retry).Align(HorizontalAlignment.Center) : null).Pad(30);

    /// <summary>A search field with a hint.</summary>
    public static (FrameworkElement view, TextBox box) Search(string hint, Action<string> changed)
    {
        var box = new TextBox
        {
            FontFamily = Forge.Body().Item1, FontSize = 15, Foreground = D.Ink0.Brush(), CaretBrush = D.Ink0.Brush(),
            VerticalContentAlignment = VerticalAlignment.Center, Background = Brushes.Transparent, BorderThickness = new Thickness(0),
        };
        System.Windows.Automation.AutomationProperties.SetName(box, hint);
        var hintText = D.Caption(hint, 15, D.Ink2);
        hintText.IsHitTestVisible = false;
        hintText.VerticalAlignment = VerticalAlignment.Center;
        box.TextChanged += (_, _) => { hintText.Visibility = box.Text.Length == 0 ? Visibility.Visible : Visibility.Collapsed; changed(box.Text); };
        var g = new Grid();
        g.Children.Add(hintText);
        g.Children.Add(box);
        var row = D.Row(10, Ui.Text("⌕", 16, D.Ink2), g.Grow());
        var b = Ui.Box(row, D.Bg, 14, 0, D.Hair);
        b.Padding = new Thickness(14, 0, 14, 0);
        b.MinHeight = 44;
        return (b, box);
    }

    /// <summary>
    /// One row of the list: the place, the name over its bar, the value in a column of fixed width (so the bars line up). This PC's row is mint
    /// (a tinted ground, mint place, bar and value); a picked run has its comparison colour round it. [first]: no hairline above it.
    /// </summary>
    internal static FrameworkElement ListRow(int rank, string name, string value, double bar, bool mine, bool first, Action onClick, string spoken,
        Color? picked = null, FrameworkElement? tail = null)
    {
        var place = Ui.Text(rank.ToString(), 15, mine ? D.Teal : D.Ink2, Forge.W.Bold, display: true).Size(34);
        place.VerticalAlignment = VerticalAlignment.Center;
        var words = Ui.VStack(7, Ui.Text(name, 16, D.Ink0, Forge.W.Medium, ui: true, wrap: true), new FractionBar(bar, mine ? D.Teal : D.Ink2.WithAlpha(0.7)));
        var score = Ui.Text(value, 18, mine ? D.Teal : D.Ink0, Forge.W.Bold, display: true, align: TextAlignment.Right).Size(96);
        score.VerticalAlignment = VerticalAlignment.Center;
        var row = D.Row(12, place, words.Grow(), score, tail);
        var b = Ui.Button(row, onClick, mine ? D.Teal.WithAlpha(0.12) : Colors.Transparent, 0, 16, 12, stroke: picked);
        b.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        b.MinHeight = 56;
        System.Windows.Automation.AutomationProperties.SetName(b, spoken);
        return new Border { BorderBrush = D.Divider.Brush(), BorderThickness = new Thickness(0, first ? 0 : 1, 0, 0), Child = b };
    }

    /// <summary>The "···" between the top of the list and this PC's row.</summary>
    internal static FrameworkElement Gap() =>
        new Border
        {
            Background = D.Bg.WithAlpha(0.5).Brush(), BorderBrush = D.Divider.Brush(), BorderThickness = new Thickness(0, 1, 0, 0), MinHeight = 30,
            Child = Ui.Text("···", 14, D.Ink2, Forge.W.Bold, ui: true, align: TextAlignment.Center).Align(HorizontalAlignment.Center, VerticalAlignment.Center),
        };

    /// <summary>The list's card: the rows inside, clipped to its rounded corners.</summary>
    internal static Border ListCard(UIElement rows)
    {
        var card = D.Card(rows, 0);
        card.SizeChanged += (_, e) => card.Clip = new RectangleGeometry(new Rect(0, 0, e.NewSize.Width, e.NewSize.Height), 20, 20);
        return card;
    }

    /// <summary>
    /// Where this PC stands: "Your Surface Laptop 5" over "#14 of 86 models" and a "Top 16%" pill — a mint-edged card. [unit]: what the places count.
    /// </summary>
    internal static FrameworkElement OwnCard(string name, int rank, int total, string unit)
    {
        var line = new WrapPanel { Orientation = Orientation.Horizontal };
        var place = D.Num($"#{rank}", 36, D.Teal);
        place.Margin = new Thickness(0, 0, 8, 0);
        place.VerticalAlignment = VerticalAlignment.Center;
        line.Children.Add(place);
        line.Children.Add(Ui.Text($"of {total} {unit}", 18, D.Ink1, ui: true, wrap: true).Also(t => t.VerticalAlignment = VerticalAlignment.Center));
        var pill = Ui.Box(Ui.Text($"Top {RankingWindow.TopPercent(rank, total)}%", 16, D.Teal, Forge.W.Bold, ui: true), D.Teal.WithAlpha(0.16), 20, 0);
        pill.Padding = new Thickness(14, 8, 14, 8);
        pill.VerticalAlignment = VerticalAlignment.Center;
        var card = Ui.Box(D.Row(12, Ui.VStack(2, Ui.Text($"Your {name}", 14, D.Ink1, Forge.W.Medium, ui: true, wrap: true), line).Grow(), pill),
            D.Teal.WithAlpha(0.08), 20, 16, D.Teal.WithAlpha(0.4));
        System.Windows.Automation.AutomationProperties.SetName(card, $"Your {name}: number {rank} of {total} {unit}, top {RankingWindow.TopPercent(rank, total)} percent");
        return card;
    }

    /// <summary>A short honest line where the own-place card would be: this PC is not on the board.</summary>
    internal static FrameworkElement NotOnBoard(string text) => D.Card(D.Body(text, 14, D.Ink1), 14, radius: 18);

    /// <summary>The YOU tag on this PC's model.</summary>
    internal static FrameworkElement You() => D.Badge("You", D.Teal).Align(HorizontalAlignment.Left, VerticalAlignment.Center);

    /// <summary>A details card over the board: [content] on a raised card with its own header, Esc or a click outside closes it.</summary>
    internal static void Popup(Grid host, Func<Action, (FrameworkElement head, FrameworkElement content)> build, double width = 760, Action? closed = null)
    {
        var window = Window.GetWindow(host);
        KeyEventHandler? esc = null;
        void Close() { host.Children.Clear(); if (window != null && esc != null) window.PreviewKeyDown -= esc; closed?.Invoke(); }
        esc = (_, k) => { if (k.Key == Key.Escape) { Close(); k.Handled = true; } };
        if (window != null) window.PreviewKeyDown += esc;
        var (head, content) = build(Close);
        var card = Ui.Box(Ui.VStack(18, head, Ui.Line(D.Divider), content), D.Raised, 20, 24, D.Hair);
        card.MaxWidth = width;
        card.Margin = new Thickness(30);
        card.VerticalAlignment = VerticalAlignment.Center;
        var scrim = new Grid { Background = Color.FromArgb(217, 0, 0, 0).Brush() };
        scrim.MouseLeftButtonUp += (s, a) => { if (a.OriginalSource == scrim) Close(); };
        scrim.Children.Add(Ui.Scroll(card));
        host.Children.Clear();
        host.Children.Add(scrim);
        Overlays.FadeIn(card);
    }
}

/// <summary>Best benchmark score per machine (phones, iPhones, Macs and PCs), highest first.</summary>
public sealed class BenchmarkBoard : Grid
{
    private List<BenchmarkDto> entries = [];
    private string query = "", error = "";
    private bool loading, loaded, sameChip, expanded;
    private int? platform;
    private readonly Flex col = Ui.VStack(14);
    private readonly Flex list = Ui.VStack(0), tools = D.Row(8);
    private readonly Border listCard;
    private readonly Grid popup;
    private readonly LazyRows rows;
    private readonly Action filtersChanged;
    // comparing two runs: click two rows (A, then B), or start from a run's details
    private bool picking;
    private readonly List<(BenchmarkDto e, int rank)> picked = [];
    private readonly ContentControl compareSlot = new();
    private readonly Action? onChallenge;

    /// <summary>The platform chip chosen on the page (null: all); the list is filtered here, so changing it fetches nothing.</summary>
    public int? Platform { set { platform = value; if (loaded) Render(); } }

    /// <summary>Only runs on this PC's chip (their socModel).</summary>
    public bool SameChip { set { sameChip = value; if (loaded) Render(); } }

    /// <summary>The search box's text: a model, maker, chip or GPU.</summary>
    public string Query { set { query = value; if (loaded) Render(); } }

    /// <summary>1 while a search is typed (the platform and chip are counted by the page).</summary>
    public int ActiveFilters => query.Trim().Length > 0 ? 1 : 0;

    public BenchmarkBoard(ScrollViewer scroll, Grid popup, Action? onChallenge, Action filtersChanged)
    {
        this.popup = popup;
        this.onChallenge = onChallenge;
        this.filtersChanged = filtersChanged;
        RenderCompareButton();
        rows = new LazyRows(scroll, list);
        listCard = LeaderboardTab.ListCard(list);
        Children.Add(col);
        // the board reloads when the connection comes back (and shows "Offline" when it goes), for as long as it is on screen
        Loaded += (_, _) => { NetworkMonitor.Shared.Changed -= ConnectionChanged; NetworkMonitor.Shared.Changed += ConnectionChanged; };
        Unloaded += (_, _) => NetworkMonitor.Shared.Changed -= ConnectionChanged;
    }

    private void ConnectionChanged() { if (!loading) _ = Load(); }

    public void LoadIfEmpty() { if (!loaded && !loading) _ = Load(); else Render(); }

    /// <summary>The board is not on screen: no more rows are built for it.</summary>
    public void Hidden() => rows.Stop();

    public void Reload() { if (!loading) _ = Load(); }

    private async Task Load()
    {
        if (loading) return;
        if (!NetworkMonitor.Shared.IsConnected) { error = "Offline"; Render(); return; }
        loading = true; error = ""; Render();
        try { entries = (await BenchmarkUpload.FetchLeaderboard()).OrderByDescending(e => e.TotalScore).ToList(); loaded = true; }
        catch (Exception e) { error = e.Message; }
        loading = false;
        Render();
    }

    private Guid? submittingId;
    private string? submitNote;

    /// <summary>This PC's verified runs that haven't reached the rankings (made offline, or not added); false when there are none.</summary>
    private bool Unsubmitted()
    {
        // the runs My PC would offer to add (current version, made on this PC), complete ones only, newest first
        var runs = MyRuns.Build(BenchmarkHistoryStore.Shared.Records, DeviceInfo.Model).Rows
            .Where(x => x.CanSubmit && x.Record.Complete).Select(x => x.Record).ToList();
        if (runs.Count == 0) return false;
        var card = Ui.VStack(12, D.Eyebrow(runs.Count == 1 ? "Your run not in the rankings yet" : $"Your {runs.Count} runs not in the rankings yet", D.Amber));
        foreach (var r in runs)
        {
            FrameworkElement action = submittingId == r.Id ? new Spinner(D.Teal, 20)
                : NetworkMonitor.Shared.IsConnected ? D.Small("Add to rankings", () => _ = Submit(r), D.Teal, enabled: submittingId == null)
                : D.Caption("Turn on the internet to add it", 12, D.Amber);
            card.Children.Add(D.Row(10, Ui.VStack(2, D.Num(r.Score.N0(), 18),
                D.Caption(r.Timestamp.ToString("d MMM yyyy · HH:mm", System.Globalization.CultureInfo.InvariantCulture), 12, D.Ink2)).Grow(), action));
        }
        if (submitNote != null) card.Children.Add(D.Caption(submitNote, 13, D.Ink1));
        col.Children.Add(D.Card(card, 16, D.Amber.WithAlpha(0.35), D.Amber.WithAlpha(0.06)));
        return true;
    }

    /// <summary>The way into My PC from the board: how many runs this PC has kept, and its best (nothing when it has none).</summary>
    private void MyRunsCard()
    {
        var h = MyRuns.Build(BenchmarkHistoryStore.Shared.Records, DeviceInfo.Model);
        if (h.Rows.Count == 0) return;
        string runs = h.Rows.Count == 1 ? $"1 run on this {ShareLinks.Device}" : $"{h.Rows.Count} runs on this {ShareLinks.Device}";
        var row = HomeView.MoreRow("▣", D.Ink1, $"My {ShareLinks.Device}", h.Best is { } b ? $"{runs} · best {b.Score.N0()}" : runs, Nav.ToMyPc);
        col.Children.Add(D.Card(row, 4));
    }

    private async Task Submit(BenchmarkRecord r)
    {
        submittingId = r.Id; Render(true);
        try
        {
            var res = await BenchmarkUpload.Submit(r);
            BenchmarkHistoryStore.Shared.MarkSubmitted(r.Id, res.Id);
            submitNote = Challenges.WithDuel($"Added · {res.Score.N0()} points · #{res.Rank} in the rankings", res.Duel);   // the duel, when it answered a challenge
        }
        catch (Exception e) { submitNote = $"Couldn't add it: {e.Message}"; }
        submittingId = null;
        await Load();
    }

    private static bool IsMine(BenchmarkDto e) => string.Equals(e.DeviceModel, DeviceInfo.Model, StringComparison.OrdinalIgnoreCase);

    /// <summary>[keep]: only what is marked on the rows changed (a pick, a submit), so the list stays as far down as it was scrolled.</summary>
    private void Render(bool keep = false)
    {
        rows.Stop();
        col.Children.Clear();
        list.Children.Clear();
        RenderCompareButton();
        filtersChanged();
        if (picking) col.Children.Add(PickHint());
        bool unsent = Unsubmitted();
        if (loading) { col.Children.Add(LeaderboardTab.Loading("Loading the rankings…", 40)); return; }
        if (error.Length > 0)
        {
            col.Children.Add(LeaderboardTab.Problem(error == "Offline" ? "You're offline. The rankings load when the internet is back." : error, () => _ = Load()));
            return;
        }
        string q = query.Trim().ToLowerInvariant();
        var ofPlatform = entries.Where(e => (platform == null || e.Os == platform) && (!sameChip || LeaderboardTab.SameChip(e.SocModel))).ToList();
        var shown = ofPlatform.Select((e, i) => (rank: i + 1, e)).Where(x => q.Length == 0 || x.e.DeviceModel.ToLowerInvariant().Contains(q)
            || x.e.DeviceManufacturer.ToLowerInvariant().Contains(q) || (x.e.GpuName?.ToLowerInvariant().Contains(q) ?? false)
            || (x.e.SocModel?.ToLowerInvariant().Contains(q) ?? false)).ToList();
        if (shown.Count == 0)
        {
            string none = ofPlatform.Count > 0 ? "No models match."
                : sameChip ? $"No runs on a {LeaderboardTab.MyChip} yet{(platform is { } sp ? $" on {LeaderboardTab.PlatformName(sp)}" : "")}."
                : platform is { } p ? $"No {LeaderboardTab.PlatformName(p)} runs yet." : "No speed tests yet. Be the first.";
            col.Children.Add(LeaderboardTab.Problem(none, null));
            MyRunsCard();
            return;
        }
        // where this PC stands: its model's place on the board as listed (the platform and chip filters count, a typed search does not)
        int own = ofPlatform.FindIndex(IsMine);
        string unit = platform == 4 ? $"{ShareLinks.Device}s" : "models";
        if (own >= 0) col.Children.Add(LeaderboardTab.OwnCard(ofPlatform[own].Name, own + 1, ofPlatform.Count, unit));
        else if (!unsent && !sameChip && (platform == null || platform == DeviceInfo.OsPlatform))
            col.Children.Add(LeaderboardTab.NotOnBoard($"Your {ShareLinks.Device} isn't in the rankings yet. A speed test that is verified and complete puts it here."));
        // the list: a short one (the top, a gap, this PC and its neighbour) until asked for all, searched or picking two
        double max = ofPlatform[0].TotalScore;
        bool full = expanded || q.Length > 0 || picking;
        if (full) rows.Fill(shown.Count, i => Row(shown[i].rank, shown[i].e, max, i == 0), keep);
        else
            foreach (var item in RankingWindow.Build(ofPlatform.Count, own >= 0 ? own : null))
            {
                if (item.GapBefore) list.Children.Add(LeaderboardTab.Gap());
                list.Children.Add(Row(item.Index + 1, ofPlatform[item.Index], max, list.Children.Count == 0));
            }
        col.Children.Add(listCard);
        // under it: all of the list (or fewer), Compare, and what the list leaves out
        tools.Children.Clear();
        bool moreToShow = RankingWindow.Build(ofPlatform.Count, own >= 0 ? own : null).Count < ofPlatform.Count;
        if (q.Length == 0 && !picking && (moreToShow || expanded))
            tools.Children.Add(D.Small(expanded ? "Show fewer" : $"Show all {ofPlatform.Count}", () => { expanded = !expanded; Render(); }, D.Teal));
        tools.Children.Add(compareSlot);
        col.Children.Add(tools);
        col.Children.Add(D.Caption("Runs with power saving on, or a busy or covered window, aren't ranked.", 13, D.Ink2));
        MyRunsCard();
    }

    /// <summary>One place on the list: the model, its bar against the best score and the score; a mint row is this PC's model.</summary>
    private FrameworkElement Row(int rank, BenchmarkDto e, double max, bool first)
    {
        bool mine = IsMine(e);
        int slot = picking ? picked.FindIndex(p => p.e.Id == e.Id) : -2;
        Color? pickColor = slot == 0 ? BenchmarkCompareView.ColorA : slot == 1 ? BenchmarkCompareView.ColorB : null;
        return LeaderboardTab.ListRow(rank, e.Name, e.TotalScore.N0(), RankingWindow.Bar(e.TotalScore, max), mine, first,
            () => { if (picking) Pick(e, rank); else OpenDetail(e, rank); },
            $"Number {rank}: {e.Name}, {e.TotalScore.N0()} points{(mine ? ", your model" : "")}", pickColor, slot >= -1 ? PickMark(slot) : null);
    }

    // ── picking two runs and comparing them ──

    private void RenderCompareButton() =>
        compareSlot.Content = D.Small(picking ? "Cancel" : "⇄ Compare", () => { if (picking) StopPicking(); else { picking = true; picked.Clear(); Render(true); } },
            D.Teal, filled: picking);

    private FrameworkElement PickHint()
    {
        string text = picked.Count == 0 ? "Pick two models to compare them" : $"Now pick the one to compare with {picked[0].e.Name}";
        return D.Card(D.Row(8, D.Title(text, 15).Grow(), D.Mono($"{picked.Count} of 2", 13, D.Teal, Forge.W.Bold)), 14, D.Teal.WithAlpha(0.3), D.Teal.WithAlpha(0.08), 14);
    }

    /// <summary>While picking: an empty ring, or the A / B the run was picked as.</summary>
    private static FrameworkElement PickMark(int slot)
    {
        Color? color = slot == 0 ? BenchmarkCompareView.ColorA : slot == 1 ? BenchmarkCompareView.ColorB : null;
        return new Border
        {
            Width = 26, Height = 26, CornerRadius = new CornerRadius(13), VerticalAlignment = VerticalAlignment.Center,
            Background = (color ?? Colors.Transparent).Brush(),
            BorderBrush = color == null ? D.Hair2.Brush() : null, BorderThickness = new Thickness(color == null ? 1.5 : 0),
            Child = color == null ? null : Ui.Text(slot == 0 ? "A" : "B", 12, D.Bg, Forge.W.Bold, align: TextAlignment.Center)
                .Align(HorizontalAlignment.Center, VerticalAlignment.Center),
        };
    }

    private void Pick(BenchmarkDto e, int rank)
    {
        int i = picked.FindIndex(p => p.e.Id == e.Id);
        if (i >= 0) picked.RemoveAt(i); else picked.Add((e, rank));
        Render(true);
        if (picked.Count == 2) OpenCompare(picked[0], picked[1]);
    }

    private void StopPicking() { picking = false; picked.Clear(); Render(true); }

    private void OpenCompare((BenchmarkDto e, int rank) a, (BenchmarkDto e, int rank) b)
    {
        bool swapped = false;
        (BenchmarkDetail a, BenchmarkDetail b)? loaded = null;
        var content = new ContentControl { HorizontalContentAlignment = HorizontalAlignment.Stretch };
        void Show()
        {
            var (x, y) = swapped ? (b, a) : (a, b);
            if (loaded is { } d)
                content.Content = BenchmarkCompareView.Body(swapped ? BenchmarkComparison.Make(d.b, d.a) : BenchmarkComparison.Make(d.a, d.b),
                    x.e, x.rank, y.e, y.rank);
        }
        async Task Load()
        {
            content.Content = LeaderboardTab.Loading("Loading both runs…");
            if (!NetworkMonitor.Shared.IsConnected) { content.Content = LeaderboardTab.Problem("You're offline.", () => _ = Load()); return; }
            try
            {
                var da = BenchmarkUpload.FetchDetail(a.e.Id);
                var db = BenchmarkUpload.FetchDetail(b.e.Id);
                await Task.WhenAll(da, db);
                if (da.Result is not { } runA || db.Result is not { } runB)
                {
                    content.Content = LeaderboardTab.Problem("One of these runs is no longer in the rankings.", null);
                    return;
                }
                loaded = (runA, runB);
                Show();
            }
            catch (Exception ex) { content.Content = LeaderboardTab.Problem(ex.Message, () => _ = Load()); }
        }
        LeaderboardTab.Popup(popup, close =>
        {
            var head = D.Row(8, D.Title("Compare", 20).Grow(), D.Icon("✕", "Close", close, 16, D.Ink1));
            // the footer: swap the sides, close (Windows has no compare share)
            var foot = D.Row(8, D.Small("⇄ Swap sides", () => { swapped = !swapped; Show(); }), Ui.Spacer(), D.Small("Close", close));
            return (head, Ui.VStack(18, content, Ui.Line(D.Divider), foot));
        }, 860, StopPicking);
        Show();
        _ = Load();
    }

    // ── one run's numbers ──

    private void OpenDetail(BenchmarkDto e, int rank)
    {
        var content = new ContentControl { HorizontalContentAlignment = HorizontalAlignment.Stretch };
        bool mine = string.Equals(e.DeviceModel, DeviceInfo.Model, StringComparison.OrdinalIgnoreCase);
        LeaderboardTab.Popup(popup, close =>
        {
            // beat this run with your next benchmark — not offered on this PC's own runs (their ids are in its history)
            var accent = ChallengeCard.Accent;
            var take = Challenges.OwnIds(BenchmarkHistoryStore.Shared.Records).Contains(e.Id) ? null : D.Small("Take the challenge", () =>
            {
                close();
                ChallengeStore.Shared.Receive(e.Id, "board",
                    new ChallengeOpponent(e.DeviceModel, e.Os, e.TotalScore, new SectionScores(e.CpuScore, e.MemScore, e.Score, e.UxScore, e.AiScore)));
                onChallenge?.Invoke();
            }, accent);
            var compare = D.Small("⇄ Compare", () =>
            {
                close();
                picking = true;
                picked.Clear();
                picked.Add((e, rank));
                Render(true);
            }, D.Teal);
            string chip = string.Join(" · ", new[] { e.SocModel, e.GpuName, DeviceInfo.OsLabel(e.Os, e.OsVersion) }.Where(s => !string.IsNullOrEmpty(s)));
            var head = D.Row(10, Ui.VStack(4, D.Row(8, D.Title(e.Name, 22), mine ? LeaderboardTab.You() : null), D.Mono(chip, 12, D.Ink2)
                .Also(t => t.TextWrapping = TextWrapping.Wrap)).Grow(), D.Icon("✕", "Close", close, 16, D.Ink1));
            var actions = new WrapPanel();
            foreach (var bt in new[] { take, compare }) if (bt != null) { bt.Margin = new Thickness(0, 0, 8, 0); actions.Children.Add(bt); }
            return (Ui.VStack(12, head, actions), content);
        });
        _ = LoadDetail(e, rank, content, mine);
    }

    private async Task LoadDetail(BenchmarkDto e, int rank, ContentControl content, bool mine)
    {
        content.Content = LeaderboardTab.Loading("Loading the run…");
        if (!NetworkMonitor.Shared.IsConnected) { content.Content = LeaderboardTab.Problem("You're offline.", () => _ = LoadDetail(e, rank, content, mine)); return; }
        try
        {
            var d = await BenchmarkUpload.FetchDetail(e.Id);
            content.Content = d == null ? LeaderboardTab.Problem("This run is no longer in the rankings.", null) : DetailBody(d, e, rank, mine);
        }
        catch (Exception ex) { content.Content = LeaderboardTab.Problem(ex.Message, () => _ = LoadDetail(e, rank, content, mine)); }
    }

    /// <summary>
    /// The run in the result's layout: (for this PC's model) the verdict pill, the highlights, the score, the five sections against the
    /// reference, share and present, then every test's numbers section by section (each opens on a click).
    /// </summary>
    private static FrameworkElement DetailBody(BenchmarkDetail d, BenchmarkDto e, int rank, bool mine)
    {
        var col = Ui.VStack(16);
        var showcase = ShowcaseRun.ForBoard(d, e);
        if (mine && ModelStatsCache.Current is { } st)
        {
            var v = ResultVerdict.Of(d.TotalScore, ModelStatsCache.ForVerdict(st), countedInStats: true, PcHealth.Name(st), d.Highlights?.FirstOrDefault()?.Text);
            if (v.Pill != null) col.Children.Add(D.Pill(v.Pill, D.Tone(v.Tone)).Align(HorizontalAlignment.Left));
            showcase = showcase with { Pill = v.Pill, PillTone = v.Tone };
        }
        // what the server finds worth telling about the run (an older server sends none)
        if (HighlightLines.View(d.Highlights, TextAlignment.Left) is { } hl) col.Children.Add(hl);
        var meta = string.Join(" · ", new[] { d.AppVersion is { } av ? $"app {av}" : null, d.OsBuild, d.Date, e.Runs > 1 ? $"best of {e.Runs} runs" : null }
            .Where(s => !string.IsNullOrEmpty(s)));
        var score = D.Row(10, D.Mono(d.TotalScore.N0(), 40, D.Ink0, Forge.W.Bold), D.Caption("points", 14, D.Ink2).Pad(0, 14, 0, 0));
        col.Children.Add(Ui.VStack(6, score, rank > 0 ? D.Mono($"#{rank} in the rankings", 14, D.Teal, Forge.W.Bold) : null, D.Caption(meta, 12, D.Ink2)));
        col.Children.Add(D.Card(Ui.VStack(12, D.Eyebrow("Sections · against the reference"),
            SectionBars.Plain([("cpu", e.CpuScore), ("mem", e.MemScore), ("gpu", e.Score), ("ux", e.UxScore), ("ai", e.AiScore)]),
            D.Caption(e.RayTracing ? $"Ray tracing: {e.Test3Fps.F(0)} fps" : "No ray tracing on this device", 12, D.Ink2)), 18));
        var tools = new WrapPanel();
        foreach (var bt in new[] { D.Small("Share", () => ShareSheet.Run(showcase)), D.Small("Present", () => PresentWindow.Open(showcase)) })
        { bt.Margin = new Thickness(0, 0, 8, 0); tools.Children.Add(bt); }
        col.Children.Add(tools);
        // what the device is made of, as the server wrote it (an older server sends none: no card)
        if (HardwareCard.Of(d.Hardware) is { } hardware) col.Children.Add(hardware);
        // the heading only over something: a run the server sent without its numbers (or with empty sections) has none
        var withNumbers = (d.Sections ?? []).Where(s => s.Groups?.Any(g => g.Rows?.Count > 0 || g.Points != null) == true).ToList();
        if (withNumbers.Count > 0) col.Children.Add(D.Eyebrow("Every test's numbers").Pad(0, 6, 0, 0));
        foreach (var s in withNumbers)
        {
            var chevron = Ui.Text("⌄", 16, D.Ink2);
            var groups = Ui.VStack(10);
            groups.Visibility = Visibility.Collapsed;
            foreach (var g in s.Groups!)
            {
                groups.Children.Add(Ui.Line(D.Divider));
                groups.Children.Add(D.Row(8, D.Eyebrow(g.Title).Grow(), g.Points is { } p ? D.Mono($"{p.N0()} pts", 12, D.Ink1, Forge.W.Bold) : null));
                foreach (var r in g.Rows ?? [])
                    groups.Children.Add(D.Row(12, D.Caption(r.Label, 13).Grow(), D.Mono(r.Value, 13, D.Ink0, Forge.W.Bold, TextAlignment.Right)
                        .Also(t => { t.TextWrapping = TextWrapping.Wrap; t.MaxWidth = 320; })));
            }
            var head = D.Row(10, D.Dot(D.Section(s.Key)), D.Title(s.Title, 15).Grow(), D.Mono(s.Score.N0(), 15, D.Ink0, Forge.W.Bold), chevron);
            var headButton = Ui.Button(head, () =>
            {
                bool open = groups.Visibility != Visibility.Visible;
                groups.Visibility = open ? Visibility.Visible : Visibility.Collapsed;
                chevron.Text = open ? "⌃" : "⌄";
            }, Colors.Transparent, 8, 0, 4);
            headButton.HorizontalContentAlignment = HorizontalAlignment.Stretch;
            System.Windows.Automation.AutomationProperties.SetName(headButton, $"{s.Title}: {s.Score.N0()}. Show its numbers");
            col.Children.Add(D.Card(Ui.VStack(10, headButton, groups), 14, null, D.Surface, 14));
        }
        return col;
    }

    /// <summary>A run's Share / Present / Export CSV in a detail.</summary>
    internal static Button Tool(string label, Action act) => D.Small(label, act);
}

/// <summary>The stress test board: runs waiting to be sent, filters, search, a run's curve, and comparing two runs.</summary>
public sealed class StressBoard : Grid
{
    private List<HammerDto> entries = [];
    private string query = "", error = "";
    private bool loading, loaded, myDevice, myOs, sameChip, expanded;
    private int? platform, durationFilter;
    private readonly Flex col = Ui.VStack(14);
    private readonly Flex list = Ui.VStack(0);
    private readonly Border listCard;
    private readonly ContentControl filters = new(), compareBar;
    private readonly Grid popup;
    private readonly LazyRows rows;
    private readonly Action filtersChanged;
    private readonly List<PendingTestResult> compare = [];
    private string? uploadError;
    private Guid? uploading;

    /// <summary>The platform chip chosen on the page (null: all); the list is filtered here, so changing it fetches nothing.</summary>
    public int? Platform { set { platform = value; if (loaded) Render(); } }

    /// <summary>Only runs on this PC's chip (their socModel).</summary>
    public bool SameChip { set { sameChip = value; if (loaded) Render(); } }

    /// <summary>The search box's text: a model, maker or Windows version.</summary>
    public string Query { set { query = value; if (loaded) Render(); } }

    /// <summary>The heat test's own chips (this model, this Windows version, the length), for the page's Filter control.</summary>
    public FrameworkElement Filters => filters;

    /// <summary>How many of the heat test's own filters and the search are on (the platform and chip are counted by the page).</summary>
    public int ActiveFilters => (myDevice ? 1 : 0) + (myOs ? 1 : 0) + (durationFilter != null ? 1 : 0) + (query.Trim().Length > 0 ? 1 : 0);

    public StressBoard(ScrollViewer scroll, Grid popup, ContentControl compareBar, Action filtersChanged)
    {
        this.popup = popup;
        this.compareBar = compareBar;
        this.filtersChanged = filtersChanged;
        rows = new LazyRows(scroll, list);
        listCard = LeaderboardTab.ListCard(list);
        Children.Add(col);
        PendingResultStore.Shared.Changed += () => Render(true);
        // the board reloads when the connection comes back (and shows "Offline" when it goes), for as long as it is on screen
        Loaded += (_, _) => { NetworkMonitor.Shared.Changed -= ConnectionChanged; NetworkMonitor.Shared.Changed += ConnectionChanged; };
        Unloaded += (_, _) => NetworkMonitor.Shared.Changed -= ConnectionChanged;
        BuildFilters();
    }

    private void ConnectionChanged() { if (!loading) _ = Load(); }

    public void LoadIfEmpty() { if (!loaded && !loading) _ = Load(); else Render(); }

    /// <summary>The board is not on screen: no more rows are built for it.</summary>
    public void Hidden() => rows.Stop();

    public void Reload() { if (!loading) _ = Load(); }

    private async Task Load()
    {
        if (loading) return;
        if (!NetworkMonitor.Shared.IsConnected) { error = "Offline"; Render(); return; }
        loading = true; error = ""; Render();
        try { entries = await Api.FetchLeaderboard(); loaded = true; }
        catch (Exception e) { error = e.Message; }
        loading = false;
        Render();
    }

    private static string DurationName(int t) => t switch { 1 => "15 min", 2 => "30 min", _ => "5 min" };
    private static string Threads(int? t) => (t ?? 1) == 0 ? "one core" : "all cores";

    private void BuildFilters()
    {
        var row = new WrapPanel();
        void Chip(bool selected, string label, Action toggle)
        {
            var b = D.FilterChip(label, selected, () => { toggle(); BuildFilters(); Render(); filtersChanged(); });
            b.Margin = new Thickness(0, 0, 8, 8);
            row.Children.Add(b);
        }
        Chip(myDevice, $"This model: {DeviceInfo.Model}", () => myDevice = !myDevice);
        Chip(myOs, $"Windows {DeviceInfo.OsVersion}", () => myOs = !myOs);
        Chip(durationFilter != null, $"Length: {(durationFilter is { } d ? DurationName(d) : "any")}",
            () => durationFilter = durationFilter switch { null => 0, 0 => 1, 1 => 2, _ => null });
        filters.Content = row;
    }

    /// <summary>[keep]: only what is marked changed (a pick, a pending run), so the list stays as far down as it was scrolled.</summary>
    private void Render(bool keep = false)
    {
        rows.Stop();
        col.Children.Clear();
        list.Children.Clear();
        PendingSection();
        if (loading) col.Children.Add(LeaderboardTab.Loading("Loading the rankings…", 30));
        else if (error.Length > 0)
            col.Children.Add(LeaderboardTab.Problem(error == "Offline" ? "You're offline. The rankings load when the internet is back." : $"Couldn't load the rankings: {error}", () => _ = Load()));
        else
        {
            var ranked = entries.Where(e => (platform == null || e.Os == platform) && (!sameChip || LeaderboardTab.SameChip(e.SocModel)))
                .OrderByDescending(e => e.StabilityPercentage).Select((e, i) => (rank: i + 1, e)).ToList();
            string q = query.Trim().ToLowerInvariant();
            var shown = ranked.Where(x =>
                (q.Length == 0 || x.e.DeviceModel.ToLowerInvariant().Contains(q) || x.e.DeviceManufacturer.ToLowerInvariant().Contains(q) || x.e.OsVersion.ToLowerInvariant().Contains(q))
                && (!myDevice || IsMine(x.e))
                && (!myOs || x.e.Os == DeviceInfo.OsPlatform && x.e.OsVersion.Contains(DeviceInfo.OsVersion))
                && (durationFilter == null || x.e.Type == durationFilter)).ToList();
            if (ranked.Count == 0)
            {
                col.Children.Add(LeaderboardTab.Problem(sameChip ? $"No heat tests on a {LeaderboardTab.MyChip} yet."
                    : platform is { } p ? $"No {LeaderboardTab.PlatformName(p)} heat tests yet." : "No heat tests yet. Be the first.", null));
            }
            else
            {
                // where this PC stands: its best heat test on the board as listed (the platform and chip filters count, the other filters and the search do not)
                int own = ranked.FindIndex(x => IsMine(x.e));
                string unit = platform == 4 ? $"{ShareLinks.Device} runs" : "runs";
                if (own >= 0) col.Children.Add(LeaderboardTab.OwnCard(ranked[own].e.Name, own + 1, ranked.Count, unit));
                else if (PendingResultStore.Shared.Results.Count == 0 && !sameChip && (platform == null || platform == DeviceInfo.OsPlatform))
                    col.Children.Add(LeaderboardTab.NotOnBoard($"No heat test of this {ShareLinks.Device} is in the rankings yet. Run one from Test."));
                if (shown.Count == 0) col.Children.Add(LeaderboardTab.Problem("No runs match.", null));
                else
                {
                    bool full = expanded || shown.Count != ranked.Count || compare.Count > 0;
                    var window = RankingWindow.Build(ranked.Count, own >= 0 ? own : null);
                    if (full) rows.Fill(shown.Count, i => Row(shown[i].rank, shown[i].e, i == 0), keep);
                    else
                        foreach (var item in window)
                        {
                            if (item.GapBefore) list.Children.Add(LeaderboardTab.Gap());
                            list.Children.Add(Row(ranked[item.Index].rank, ranked[item.Index].e, list.Children.Count == 0));
                        }
                    col.Children.Add(listCard);
                    if (shown.Count == ranked.Count && compare.Count == 0 && (window.Count < ranked.Count || expanded))
                        col.Children.Add(D.Small(expanded ? "Show fewer" : $"Show all {ranked.Count}", () => { expanded = !expanded; Render(); }, D.Teal).Align(HorizontalAlignment.Left));
                }
            }
            col.Children.Add(D.Caption("Stays fast is the speed a run kept to its end, against its starting speed.", 13, D.Ink2));
        }
        RenderCompareBar();
    }

    private static bool IsMine(HammerDto e) => string.Equals(e.DeviceModel, DeviceInfo.Model, StringComparison.OrdinalIgnoreCase);

    /// <summary>A board row as a run to compare (the online run's curve is fetched when it is needed).</summary>
    internal static PendingTestResult ToPending(HammerDto e, List<DeviceHammerStamp>? stamps = null) => new()
    {
        Timestamp = DateTimeOffset.UtcNow.ToUnixTimeSeconds(),
        DurationSeconds = e.Type == 0 ? 300 : e.Type == 1 ? 900 : 1800,
        TestDurationType = e.Type, TestThreadingType = e.TestThreadingType,
        MinStability = e.StabilityPercentage, FinalStability = e.StabilityPercentage,
        Stamps = stamps ?? [], DeviceModel = e.DeviceModel, DeviceManufacturer = e.DeviceManufacturer, OsVersion = e.OsVersion,
        SessionId = e.Id,
    };

    internal static bool Same(PendingTestResult a, PendingTestResult b) => a.SessionId > 0 && b.SessionId > 0 ? a.SessionId == b.SessionId : a.Id == b.Id;

    private void ToggleCompare(PendingTestResult run)
    {
        int i = compare.FindIndex(r => Same(r, run));
        if (i >= 0) compare.RemoveAt(i);
        else
        {
            if (compare.Count > 0 && (compare[0].TestThreadingType ?? 1) != (run.TestThreadingType ?? 1))
            {
                BoardNotice.Show(popup, "These two can't be compared",
                    $"One ran on {Threads(compare[0].TestThreadingType)}, the other on {Threads(run.TestThreadingType)}. Pick two runs of the same kind.");
                return;
            }
            compare.Add(run);
            if (compare.Count >= 2) { OpenComparison(); }
        }
        Render(true);
    }

    private void RenderCompareBar()
    {
        if (compare.Count == 0) { compareBar.Content = null; return; }
        string mode = Threads(compare[0].TestThreadingType);
        var text = Ui.VStack(2, Ui.Text($"{compare.Count} of 2 picked · {mode}", 15, D.Bg, Forge.W.Bold, display: true),
            Ui.Text(compare.Count == 1 ? $"Pick one more {mode} run to compare" : "Open the side-by-side comparison", 13, D.Bg.WithAlpha(0.75)));
        var open = Ui.Button(D.Row(12, Ui.Text("⇄", 18, D.Bg, Forge.W.Bold), text.Grow()), () => { if (compare.Count >= 2) OpenComparison(); },
            Colors.Transparent, 12, 0, 0);
        open.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        var row = D.Row(8, open.Grow(), Ui.Button("Clear", () => { compare.Clear(); Render(true); }, D.Bg.WithAlpha(0.15), D.Bg, 13, radius: 12, padV: 8));
        compareBar.Content = Ui.Box(row, D.Teal, 16, 14);
    }

    private void PendingSection()
    {
        var pending = PendingResultStore.Shared.Results;
        if (pending.Count == 0) return;
        var col = Ui.VStack(14, D.Eyebrow(pending.Count == 1 ? "1 run saved on this PC, not sent yet" : $"{pending.Count} runs saved on this PC, not sent yet", D.Amber));
        foreach (var p in pending)
        {
            bool selected = compare.Any(r => r.Id == p.Id);
            var top = D.Row(8,
                Ui.VStack(3, D.Title(p.Name, 15), D.Mono($"{DurationName(p.TestDurationType)} · {Threads(p.TestThreadingType)}", 11, D.Ink2)).Grow(),
                Ui.VStack(2, D.Mono($"{p.FinalStability:0.0}%", 15, D.Ink0, Forge.W.Bold, TextAlignment.Right),
                    D.Caption("stability", 12, D.Ink2).Also(t => t.TextAlignment = TextAlignment.Right)));
            var actions = new WrapPanel();
            void Add(FrameworkElement e) { e.Margin = new Thickness(0, 0, 8, 6); actions.Children.Add(e); }
            Add(D.Small(selected ? "✓ Picked" : "⇄ Compare", () => ToggleCompare(p), D.Teal, filled: selected));
            if (!ValidityFlag.Submittable(p.ValidityFlags ?? 0))
                Add(D.Caption("Unverified — can't go to the rankings", 13, D.Amber).Align(HorizontalAlignment.Left, VerticalAlignment.Center));
            else if (NetworkMonitor.Shared.IsConnected)
            {
                if (uploading == p.Id) Add(D.Row(8, new Spinner(D.Teal, 18), D.Caption("Adding…", 13)));
                else Add(D.Small("Add to rankings", () => _ = Submit(p), D.Teal, enabled: uploading == null));
            }
            else Add(D.Caption("Turn on the internet to add it", 13, D.Amber).Align(HorizontalAlignment.Left, VerticalAlignment.Center));
            Add(D.Small("Delete", () => PendingResultStore.Shared.Delete(p.Id), D.EmberText));
            var run = Ui.VStack(10, top, actions);
            if (uploadError != null && uploading == null) run.Children.Add(D.Caption(uploadError, 12, D.EmberText));
            col.Children.Add(run);
        }
        list.Children.Add(D.Card(col, 16, D.Amber.WithAlpha(0.35), D.Amber.WithAlpha(0.06)));
    }

    private async Task Submit(PendingTestResult p)
    {
        uploading = p.Id; uploadError = null; Render(true);
        try
        {
            var id = await Api.SubmitStress(p);
            PendingResultStore.Shared.Delete(p.Id);
            if (id is { } serverId) RunHistoryStore.Shared.SetServerId(p.Id, serverId);   // the run's page, for sharing it
        }
        catch (Exception e) { uploadError = e.Message; }
        uploading = null;
        Render(true);
        _ = Load();
    }

    /// <summary>One place on the list: the model, its bar (the speed kept, from 80 % to 100 %) and the percentage; the compare toggle beside it.</summary>
    private FrameworkElement Row(int rank, HammerDto e, bool first)
    {
        var run = ToPending(e);
        bool selected = compare.Any(r => Same(r, run));
        bool mine = IsMine(e);
        var open = LeaderboardTab.ListRow(rank, e.Name, $"{e.StabilityPercentage:0.0}%", RankingWindow.KeptBar(e.StabilityPercentage), mine, first,
            () => OpenDetail(e), $"Number {rank}: {e.Name}, keeps {e.StabilityPercentage:0.0}% of its speed{(mine ? ", your model" : "")}",
            selected ? D.Teal : null);
        var pick = Ui.Button(Ui.Text(selected ? "✓" : "⇄", 16, selected ? D.OnTeal : D.Teal, Forge.W.Bold), () => ToggleCompare(run),
            selected ? D.Teal : Colors.Transparent, 14, 0, 0, stroke: selected ? D.Teal : D.Hair2).Size(44, 44);
        System.Windows.Automation.AutomationProperties.SetName(pick, selected ? $"Remove {e.Name} from the comparison" : $"Compare {e.Name}");
        pick.VerticalAlignment = VerticalAlignment.Center;
        pick.Margin = new Thickness(0, 0, 10, 0);
        var row = D.Row(0, open.Grow(), pick);
        return new Border { BorderBrush = D.Divider.Brush(), BorderThickness = new Thickness(0, 0, 0, 0), Child = row };
    }

    // ── the run's curve ──

    private void OpenDetail(HammerDto e)
    {
        var content = new ContentControl { HorizontalContentAlignment = HorizontalAlignment.Stretch };
        LeaderboardTab.Popup(popup, close =>
        {
            var head = D.Row(8, Ui.VStack(4, D.Title(e.Name, 22), D.Mono($"{e.DeviceManufacturer} · {DeviceInfo.OsLabel(e.Os, e.OsVersion)}", 12, D.Ink2)).Grow(),
                D.Icon("✕", "Close", close, 16, D.Ink1));
            return (head, content);
        });
        _ = LoadDetail(e, content);
    }

    private async Task LoadDetail(HammerDto e, ContentControl content)
    {
        content.Content = LeaderboardTab.Loading("Loading the run's curve…");
        try
        {
            var stamps = await Api.FetchStamps(e.Id);
            // the curve against its own start (the median of its first 5 seconds): no raw work units, which mean nothing across platforms
            var all = StressCurve.OfFirstSeconds(stamps.Select(s => (s.ElapsedMs, s.Score)).ToList());
            var curve = StressCurve.Downsample(all, 240).Select(p => (p.Seconds, p.Percent)).ToList();
            int? slowdown = StressSlowdown.FirstSec(stamps.Select(s => (s.ElapsedMs, (double)s.Score)).ToList());
            int minutes = StressCurve.Minutes(e.Type);
            double covered = stamps.Count > 0 ? stamps[^1].ElapsedMs / 1000.0 : 0;
            FrameworkElement R(string l, string v) => D.Row(8, D.Caption(l, 13).Grow(), D.Mono(v, 13, D.Ink0, Forge.W.Bold));
            var headline = Ui.VStack(4, D.Title(CompareWords.KeepsLine(e.StabilityPercentage, minutes), 24),
                D.Caption("stability: average speed ÷ starting speed", 13, D.Ink2));
            var summary = D.Card(D.Rows(
            [
                R("Stability", $"{e.StabilityPercentage:0.0}%"),
                R("Length", $"{DurationName(e.Type)} · {Threads(e.TestThreadingType)}"),
                R("First slowdown", slowdown is { } sl ? StressSlowdown.Clock(sl) : covered >= 70 ? "None" : "—"),
                R("Lowest point", all.Count > 0 ? $"{all.Min(p => p.Percent):0}% of its start" : "—"),
                R("Samples recorded", stamps.Count.ToString()),
            ], 10), 18);
            var add = D.Secondary("⇄ Add to the comparison", () => { popup.Children.Clear(); ToggleCompare(ToPending(e, stamps)); }, height: 48);
            var tools = new WrapPanel();
            foreach (var bt in new[]
            {
                D.Small("Share", () => ShareSheet.Run(ShowcaseRun.ForBoard(e, stamps))),
                D.Small("Present", () => PresentWindow.Open(ShowcaseRun.ForBoard(e, stamps))),
                D.Small("Export CSV", () => ShareSheet.SaveCsv(ShareLinks.CsvFileName(true, e.Name, e.CreatedAt?.ToLocalTime() ?? DateTime.Now),
                    RunCsv.BoardStress(stamps.Select(x => (x.ElapsedMs, x.Score, x.ThermalState))))),
            }) { bt.Margin = new Thickness(0, 0, 8, 0); tools.Children.Add(bt); }
            var chart = Ui.VStack(12, new SpeedChart(curve, minutes, slowdown),
                D.Row(16, D.Row(6, D.Dot(D.Teal), D.Caption("Speed, % of its starting speed", 12, D.Ink1)),
                    slowdown != null ? D.Row(6, D.Mono("┆", 13, D.Amber), D.Caption("First slowdown", 12, D.Ink1)) : null));
            if (stamps.Count > 0 && covered < minutes * 60 * 0.9)
                chart.Children.Add(D.Caption($"The curve covers only the first {StressSlowdown.Clock((int)covered)} of {minutes} min: that's all its app sent.", 12, D.Amber));
            content.Content = Ui.VStack(18, headline, summary, tools, D.Eyebrow("Speed over the run"), D.Card(chart, 18), add);
        }
        catch (Exception ex)
        {
            content.Content = LeaderboardTab.Problem($"Couldn't load the run's curve: {ex.Message}", () => _ = LoadDetail(e, content));
        }
    }

    // ── two runs side by side ──

    private void OpenComparison()
    {
        void Close() { popup.Children.Clear(); compare.Clear(); Render(true); }
        var scrim = new Grid { Background = D.Bg.Brush() };
        scrim.Children.Add(Ui.Scroll(new RunComparison(compare.ElementAtOrDefault(0), compare.ElementAtOrDefault(1), entries, Close)));
        popup.Children.Clear();
        popup.Children.Add(scrim);
        Overlays.FadeIn(scrim, 1);
    }
}
