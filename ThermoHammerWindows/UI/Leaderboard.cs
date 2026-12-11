using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// RANKINGS (Rankings.dc.html) — the existing boards in the new look: Full
// benchmark / Stress test, the platform chips the app had and "Same chip as
// mine", one honest line about what the list is, then the rows (rank, model and
// chip, value and run count; this PC's model marked YOU). A row opens the run's
// details; Compare, Take the challenge, the runs waiting to be sent and the way
// into My PC stay where they were.
// ─────────────────────────────────────────────────────────────────────────────

/// <summary>The Rankings tab: the benchmark board (default) or the stress test board, filtered by platform and chip.</summary>
public sealed class LeaderboardTab : Grid
{
    private int board;
    private int? platform;                       // null: every platform
    private bool sameChip;
    private readonly ContentControl tabs = new(), chips = new(), body = new();
    private readonly TextBlock note = D.Caption("", 13, D.Ink2);
    private readonly BenchmarkBoard benchmark;
    private readonly StressBoard stress = new();

    /// <summary>[onChallenge]: a run's Take the challenge set it as the challenge — back to Home, where its card is.</summary>
    public LeaderboardTab(Action? onChallenge = null)
    {
        benchmark = new BenchmarkBoard(onChallenge);
        MaxWidth = 900;
        RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        RowDefinitions.Add(new RowDefinition());
        var head = Ui.VStack(14, D.H1("Rankings"), tabs, chips, note).Pad(28, 28, 28, 6);
        Children.Add(head);
        SetRow(body, 1);
        Children.Add(body);
        ShowChips();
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
        tabs.Content = D.Segmented([(0, "Full benchmark"), (1, "Stress test")], board, Show);
        body.Content = board == 0 ? benchmark : stress;
        note.Text = board == 0
            ? "Each model's best verified run, across all five sections. Runs with power saving on, a busy or covered window aren't ranked."
            : "Verified stress test runs, by stability: how much of its starting speed it kept to the end. Pick two to compare them.";
        Appeared();
    }

    /// <summary>All, then the platforms the boards had as tabs, and Same chip as mine.</summary>
    private void ShowChips()
    {
        var row = new WrapPanel();
        void Add(Button b) { b.Margin = new Thickness(0, 0, 8, 8); row.Children.Add(b); }
        foreach (int? p in new int?[] { null, 4, 3, 2, 1 })
        {
            int? pp = p;
            Add(D.FilterChip(p == null ? "All" : PlatformName(p), platform == p, () => Pick(pp)));
        }
        if (MyChip.Length > 0) Add(D.FilterChip("Same chip as mine", sameChip, () => { sameChip = !sameChip; ShowChips(); benchmark.SameChip = sameChip; stress.SameChip = sameChip; }));
        chips.Content = row;
    }

    private void Pick(int? p)
    {
        platform = p;
        ShowChips();
        benchmark.Platform = p;
        stress.Platform = p;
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
            FontFamily = Forge.Display().Item1, FontSize = 15, Foreground = D.Ink0.Brush(), CaretBrush = D.Ink0.Brush(),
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
        var b = Ui.Box(row, D.Surface, 14, 0, D.Hair);
        b.Padding = new Thickness(14, 0, 14, 0);
        b.MinHeight = 44;
        return (b, box);
    }

    /// <summary>A board row's frame: this PC's model in teal, a picked run in its comparison colour.</summary>
    internal static Button RowButton(UIElement content, Action onClick, bool mine, Color? picked, string name)
    {
        var b = Ui.Button(content, onClick, mine ? D.Teal.WithAlpha(0.08) : D.Surface, 14, 16, 12,
            stroke: picked ?? (mine ? D.Teal.WithAlpha(0.45) : D.Divider));
        b.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        System.Windows.Automation.AutomationProperties.SetName(b, name);
        return b;
    }

    /// <summary>The YOU tag on this PC's model.</summary>
    internal static FrameworkElement You() => Ui.Box(Ui.Text("YOU", 10, D.Bg, Forge.W.Bold), D.Teal, 6, 0).Also(b => b.Padding = new Thickness(6, 1, 6, 1))
        .Align(HorizontalAlignment.Left, VerticalAlignment.Center);

    /// <summary>A details card over the board: [content] on a raised card with its own header, Esc or a click outside closes it.</summary>
    internal static void Popup(Grid host, Func<Action, (FrameworkElement head, FrameworkElement content)> build, double width = 760, Action? closed = null)
    {
        var window = Window.GetWindow(host);
        KeyEventHandler? esc = null;
        void Close() { host.Children.Clear(); if (window != null && esc != null) window.PreviewKeyDown -= esc; closed?.Invoke(); }
        esc = (_, k) => { if (k.Key == Key.Escape) { Close(); k.Handled = true; } };
        if (window != null) window.PreviewKeyDown += esc;
        var (head, content) = build(Close);
        var card = Ui.Box(Ui.VStack(18, head, Ui.Line(D.Divider), content), D.Raised, 18, 24, D.Hair);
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
    private bool loading, loaded, sameChip;
    private int? platform;
    private readonly Flex list = Ui.VStack(8);
    private readonly Grid popup = new();
    private readonly Button refresh;
    private readonly LazyRows rows;
    // comparing two runs: click two rows (A, then B), or start from a run's details
    private bool picking;
    private readonly List<(BenchmarkDto e, int rank)> picked = [];
    private readonly ContentControl compareSlot = new();
    private readonly Action? onChallenge;

    /// <summary>The platform chip chosen on the page (null: all); the list is filtered here, so changing it fetches nothing.</summary>
    public int? Platform { set { platform = value; if (loaded) Render(); } }

    /// <summary>Only runs on this PC's chip (their socModel).</summary>
    public bool SameChip { set { sameChip = value; if (loaded) Render(); } }

    public BenchmarkBoard(Action? onChallenge = null)
    {
        this.onChallenge = onChallenge;
        refresh = D.Icon("↻", "Reload the rankings", () => _ = Load(), 18, D.Ink1);
        RenderCompareButton();
        var (search, _) = LeaderboardTab.Search("Search a model, chip or GPU", q => { query = q; Render(); });
        var head = D.Row(8, search.Grow(), compareSlot, refresh);
        var scroll = Ui.Scroll(Ui.VStack(10, head, list).Pad(28, 8, 28, 40));
        rows = new LazyRows(scroll, list);
        Children.Add(scroll);
        Children.Add(popup);
        // the board reloads when the connection comes back (and shows "Offline" when it goes), for as long as it is on screen
        Loaded += (_, _) => { NetworkMonitor.Shared.Changed -= ConnectionChanged; NetworkMonitor.Shared.Changed += ConnectionChanged; };
        Unloaded += (_, _) => NetworkMonitor.Shared.Changed -= ConnectionChanged;
    }

    private void ConnectionChanged() { if (!loading) _ = Load(); }

    public void LoadIfEmpty() { if (!loaded && !loading) _ = Load(); }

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

    /// <summary>This PC's verified runs that haven't reached the rankings (made offline, or not added).</summary>
    private void Unsubmitted()
    {
        // the runs My PC would offer to add (current version, made on this PC), complete ones only, newest first
        var runs = MyRuns.Build(BenchmarkHistoryStore.Shared.Records, DeviceInfo.Model).Rows
            .Where(x => x.CanSubmit && x.Record.Complete).Select(x => x.Record).ToList();
        if (runs.Count == 0) return;
        var col = Ui.VStack(12, D.Eyebrow(runs.Count == 1 ? "Your run not in the rankings yet" : $"Your {runs.Count} runs not in the rankings yet", D.Amber));
        foreach (var r in runs)
        {
            FrameworkElement action = submittingId == r.Id ? new Spinner(D.Teal, 20)
                : NetworkMonitor.Shared.IsConnected ? D.Small("Add to rankings", () => _ = Submit(r), D.Teal, enabled: submittingId == null)
                : D.Caption("Turn on the internet to add it", 12, D.Amber);
            col.Children.Add(D.Row(10, Ui.VStack(2, D.Mono(r.Score.N0(), 18, D.Ink0, Forge.W.Bold),
                D.Caption(r.Timestamp.ToString("d MMM yyyy · HH:mm", System.Globalization.CultureInfo.InvariantCulture), 12, D.Ink2)).Grow(), action));
        }
        if (submitNote != null) col.Children.Add(D.Caption(submitNote, 13, D.Ink1));
        list.Children.Add(D.Card(col, 16, D.Amber.WithAlpha(0.35), D.Amber.WithAlpha(0.06)));
    }

    /// <summary>The way into My PC from the board: how many runs this PC has kept, and its best (nothing when it has none).</summary>
    private void MyRunsCard()
    {
        var h = MyRuns.Build(BenchmarkHistoryStore.Shared.Records, DeviceInfo.Model);
        if (h.Rows.Count == 0) return;
        string runs = h.Rows.Count == 1 ? $"1 run on this {ShareLinks.Device}" : $"{h.Rows.Count} runs on this {ShareLinks.Device}";
        var row = HomeView.MoreRow("▣", D.Teal, $"My {ShareLinks.Device}", h.Best is { } b ? $"{runs} · best {b.Score.N0()}" : runs, Nav.ToMyPc);
        list.Children.Add(D.Card(row, 4));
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

    /// <summary>[keep]: only what is marked on the rows changed (a pick, a submit), so the list stays as far down as it was scrolled.</summary>
    private void Render(bool keep = false)
    {
        refresh.IsEnabled = !loading;
        rows.Stop();
        list.Children.Clear();
        RenderCompareButton();
        if (picking) list.Children.Add(PickHint());
        MyRunsCard();
        Unsubmitted();
        if (loading) { list.Children.Add(LeaderboardTab.Loading("Loading the rankings…", 40)); return; }
        if (error.Length > 0)
        {
            list.Children.Add(LeaderboardTab.Problem(error == "Offline" ? "You're offline. The rankings load when the internet is back." : error, () => _ = Load()));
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
                : platform is { } p ? $"No {LeaderboardTab.PlatformName(p)} runs yet." : "No benchmark runs yet — be the first.";
            list.Children.Add(LeaderboardTab.Problem(none, null));
            return;
        }
        rows.Fill(shown.Count, i =>
        {
            var (rank, e) = shown[i];
            return Row(rank, e, string.Equals(e.DeviceModel, DeviceInfo.Model, StringComparison.OrdinalIgnoreCase));
        }, keep);
    }

    /// <summary>Rank, the model with its chip (and GPU, platform), the total and how many runs it has.</summary>
    private FrameworkElement Row(int rank, BenchmarkDto e, bool mine)
    {
        var rankText = D.Mono($"{rank}", 15, rank <= 3 ? D.Ink0 : D.Ink2, Forge.W.Bold).Size(40);
        rankText.VerticalAlignment = VerticalAlignment.Center;
        string chip = string.Join(" · ", new[] { e.SocModel, e.GpuName, DeviceInfo.OsLabel(e.Os, e.OsVersion) }.Where(s => !string.IsNullOrEmpty(s)));
        var nameRow = D.Row(8, D.Title(e.Name, 15), mine ? LeaderboardTab.You() : null);
        var name = Ui.VStack(3, nameRow, D.Mono(chip, 11, D.Ink2).Also(t => t.TextWrapping = TextWrapping.Wrap));
        var value = Ui.VStack(2, D.Mono(e.TotalScore.N0(), 15, D.Ink0, Forge.W.Bold, TextAlignment.Right),
            D.Caption(e.Runs == 1 ? "1 run" : $"{e.Runs} runs", 12, D.Ink2).Also(t => t.TextAlignment = TextAlignment.Right));
        int slot = picking ? picked.FindIndex(p => p.e.Id == e.Id) : -2;
        var row = D.Row(12, rankText, name.Grow(), value, slot >= -1 ? PickMark(slot) : Ui.Text("›", 20, D.Ink2, Forge.W.Bold));
        Color? pickColor = slot == 0 ? BenchmarkCompareView.ColorA : slot == 1 ? BenchmarkCompareView.ColorB : null;
        return LeaderboardTab.RowButton(row, () => { if (picking) Pick(e, rank); else OpenDetail(e, rank); }, mine, pickColor,
            $"Number {rank}: {e.Name}, {e.TotalScore.N0()} points{(mine ? ", your model" : "")}");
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
    private bool loading, loaded, myDevice, myOs, sameChip;
    private int? platform, durationFilter;
    private readonly Flex list = Ui.VStack(8);
    private readonly ContentControl filters = new(), compareBar = new();
    private readonly Grid popup = new();
    private readonly Button refresh;
    private readonly LazyRows rows;
    private readonly List<PendingTestResult> compare = [];
    private string? uploadError;
    private Guid? uploading;

    /// <summary>The platform chip chosen on the page (null: all); the list is filtered here, so changing it fetches nothing.</summary>
    public int? Platform { set { platform = value; if (loaded) Render(); } }

    /// <summary>Only runs on this PC's chip (their socModel).</summary>
    public bool SameChip { set { sameChip = value; if (loaded) Render(); } }

    public StressBoard()
    {
        refresh = D.Icon("↻", "Reload the rankings", () => _ = Load(), 18, D.Ink1);
        var (search, _) = LeaderboardTab.Search("Search a model, maker or Windows version", q => { query = q; Render(); });
        var scroll = Ui.Scroll(Ui.VStack(10, D.Row(8, search.Grow(), refresh), filters, list).Pad(28, 8, 28, 100));
        rows = new LazyRows(scroll, list);
        Children.Add(scroll);
        compareBar.VerticalAlignment = VerticalAlignment.Bottom;
        compareBar.Margin = new Thickness(28, 16, 28, 20);
        Children.Add(compareBar);
        Children.Add(popup);
        PendingResultStore.Shared.Changed += () => Render(true);
        // the board reloads when the connection comes back (and shows "Offline" when it goes), for as long as it is on screen
        Loaded += (_, _) => { NetworkMonitor.Shared.Changed -= ConnectionChanged; NetworkMonitor.Shared.Changed += ConnectionChanged; };
        Unloaded += (_, _) => NetworkMonitor.Shared.Changed -= ConnectionChanged;
        BuildFilters();
    }

    private void ConnectionChanged() { if (!loading) _ = Load(); }

    public void LoadIfEmpty() { if (!loaded && !loading) _ = Load(); else Render(); }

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
            var b = D.FilterChip(label, selected, () => { toggle(); BuildFilters(); Render(); });
            b.Margin = new Thickness(0, 0, 8, 8);
            row.Children.Add(b);
        }
        Chip(myDevice, $"This model: {DeviceInfo.Model}", () => myDevice = !myDevice);
        Chip(myOs, $"Windows {DeviceInfo.OsVersion}", () => myOs = !myOs);
        Chip(durationFilter != null, $"Length: {(durationFilter is { } d ? DurationName(d) : "all")}",
            () => durationFilter = durationFilter switch { null => 0, 0 => 1, 1 => 2, _ => null });
        filters.Content = row;
    }

    /// <summary>[keep]: only what is marked changed (a pick, a pending run), so the list stays as far down as it was scrolled.</summary>
    private void Render(bool keep = false)
    {
        refresh.IsEnabled = !loading;
        rows.Stop();
        list.Children.Clear();
        PendingSection();
        if (loading) { list.Children.Add(LeaderboardTab.Loading("Loading the rankings…", 30)); }
        else if (error.Length > 0)
            list.Children.Add(LeaderboardTab.Problem(error == "Offline" ? "You're offline. The rankings load when the internet is back." : $"Couldn't load the rankings: {error}", () => _ = Load()));
        else
        {
            var ranked = entries.Where(e => (platform == null || e.Os == platform) && (!sameChip || LeaderboardTab.SameChip(e.SocModel)))
                .OrderByDescending(e => e.StabilityPercentage).Select((e, i) => (rank: i + 1, e)).ToList();
            string q = query.Trim().ToLowerInvariant();
            var shown = ranked.Where(x =>
                (q.Length == 0 || x.e.DeviceModel.ToLowerInvariant().Contains(q) || x.e.DeviceManufacturer.ToLowerInvariant().Contains(q) || x.e.OsVersion.ToLowerInvariant().Contains(q))
                && (!myDevice || string.Equals(x.e.DeviceModel, DeviceInfo.Model, StringComparison.OrdinalIgnoreCase))
                && (!myOs || x.e.Os == DeviceInfo.OsPlatform && x.e.OsVersion.Contains(DeviceInfo.OsVersion))
                && (durationFilter == null || x.e.Type == durationFilter)).ToList();
            if (ranked.Count == 0 && sameChip)
                list.Children.Add(LeaderboardTab.Problem($"No stress test runs on a {LeaderboardTab.MyChip} yet.", null));
            else if (ranked.Count == 0 && platform is { } p)
                list.Children.Add(LeaderboardTab.Problem($"No {LeaderboardTab.PlatformName(p)} runs yet.", null));
            else if (shown.Count == 0) list.Children.Add(LeaderboardTab.Problem("No runs match.", null));
            rows.Fill(shown.Count, i => Row(shown[i].rank, shown[i].e), keep);
        }
        RenderCompareBar();
    }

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

    /// <summary>Rank, the model with its platform and kind of run, its stability; the compare toggle beside it.</summary>
    private FrameworkElement Row(int rank, HammerDto e)
    {
        var run = ToPending(e);
        bool selected = compare.Any(r => Same(r, run));
        bool mine = string.Equals(e.DeviceModel, DeviceInfo.Model, StringComparison.OrdinalIgnoreCase);
        var rankText = D.Mono($"{rank}", 15, rank <= 3 ? D.Ink0 : D.Ink2, Forge.W.Bold).Size(40);
        rankText.VerticalAlignment = VerticalAlignment.Center;
        string chip = string.Join(" · ", new[] { e.SocModel, DeviceInfo.OsLabel(e.Os, e.OsVersion), DurationName(e.Type), Threads(e.TestThreadingType) }
            .Where(s => !string.IsNullOrEmpty(s)));
        var name = Ui.VStack(3, D.Row(8, D.Title(e.Name, 15), mine ? LeaderboardTab.You() : null), D.Mono(chip, 11, D.Ink2).Also(t => t.TextWrapping = TextWrapping.Wrap));
        var value = Ui.VStack(2, D.Mono($"{e.StabilityPercentage:0.0}%", 15, D.Ink0, Forge.W.Bold, TextAlignment.Right),
            D.Caption("stability", 12, D.Ink2).Also(t => t.TextAlignment = TextAlignment.Right));
        var open = LeaderboardTab.RowButton(D.Row(12, rankText, name.Grow(), value, Ui.Text("›", 20, D.Ink2, Forge.W.Bold)), () => OpenDetail(e), mine,
            selected ? D.Teal : null, $"Number {rank}: {e.Name}, {e.StabilityPercentage:0.0}% stability{(mine ? ", your model" : "")}");
        var pick = Ui.Button(Ui.Text(selected ? "✓" : "⇄", 16, selected ? D.Bg : D.Teal, Forge.W.Bold), () => ToggleCompare(run),
            selected ? D.Teal : D.Surface, 14, 0, 0, stroke: selected ? D.Teal : D.Hair2).Size(44, 44);
        System.Windows.Automation.AutomationProperties.SetName(pick, selected ? $"Remove {e.Name} from the comparison" : $"Compare {e.Name}");
        pick.VerticalAlignment = VerticalAlignment.Center;
        return D.Row(10, pick, open.Grow());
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
