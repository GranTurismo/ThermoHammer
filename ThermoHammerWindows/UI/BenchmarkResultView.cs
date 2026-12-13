using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using ThermoHammer.Engine;
using ThermoHammer.Engine.Ai;
using ThermoHammer.Engine.Ux;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// RESULT (Result.dc.html) — one question: "is my PC fine?". The first screen is
// one block: a status pill, the score, "Faster than 64% of <model>" (the number
// in mint, the server's words), a Slower · Typical · Faster bar with You marked,
// one plain sentence with the conditions under it, the status row ("Added to the
// rankings · Change"), See rankings and Challenge a friend. Everything the screen
// had before is below it (on a wide window, in the second column): what the run
// recorded, the server's other highlights, the sections against a typical unit,
// share, present, export, the PC check and every test's numbers. The same screen
// shows an earlier run from My PC or Home.
// ─────────────────────────────────────────────────────────────────────────────

public sealed class BenchmarkResultView : Grid
{
    private readonly BenchmarkResult? result;     // the run just finished; null for an earlier run (its record only)
    private readonly BenchmarkRecord record;
    private readonly Action onClose, onRetest, onRankings;
    private readonly ContentControl body = new();
    private ModelStats? stats;
    private bool statsLoaded, statsCountRun;      // statsCountRun: fetched after this run reached the board, so they include it
    private bool submitted, submittingNow, detailsOpen;
    private string? submitError;
    private int? rank;                            // its place on the leaderboard, once submitted from here
    private List<Highlight> highlights = [];      // what the server found worth telling about it (kept for this screen only)
    private ChallengeDuel? duel;                  // the challenge it answered, when the submit took one with it
    private Task<bool>? submitting;
    private bool autoSendHandled;                 // the run's auto-send decision was made (once per screen: a failed send is not retried by itself)

    private int Total => result?.Total ?? record.Score;
    private int Flags => result?.ValidityFlags ?? record.ValidityFlags;
    private bool Complete => result?.IsComplete ?? record.Complete;
    private bool Rankable => Flags == 0 && Complete;
    private string Model => PcHealth.Name(stats);

    /// <summary>
    /// [result]: the run just finished (null: an earlier run, from its [record]). [onClose]: Keep result / ✕; [onRetest]: Fix and re-test
    /// (Before we start); [onRankings]: See rankings.
    /// </summary>
    public BenchmarkResultView(BenchmarkResult? result, BenchmarkRecord record, Action onClose, Action onRetest, Action onRankings)
    {
        this.result = result;
        this.record = record;
        this.onClose = onClose;
        this.onRetest = onRetest;
        this.onRankings = onRankings;
        submitted = record.Submitted;
        statsCountRun = RunWords.Counted(record);   // statistics cached since it reached the board already count it
        Background = D.Bg.Brush();
        Children.Add(Ui.Scroll(body));
        Loaded += (_, _) => { NetworkMonitor.Shared.Changed += OnNetwork; MaybeAutoSend(); };
        Unloaded += (_, _) => NetworkMonitor.Shared.Changed -= OnNetwork;
        stats = ModelStatsCache.Current;
        Render();
        _ = LoadStats(fresh: true);
    }

    private void OnNetwork()
    {
        if (NetworkMonitor.Shared.IsConnected && !statsLoaded) _ = LoadStats(fresh: true);
        else Render();
        MaybeAutoSend();   // a run that finished offline is handled once the connection is back
    }

    /// <summary>
    /// Auto-send (AutoSend.Decide) for the run just finished, once per screen: sends it by the Add to rankings button's own path unless
    /// My PC's switch was turned off (it is on until then, and nothing is asked). An earlier run opened from Home or My PC is never sent
    /// by opening it.
    /// </summary>
    private void MaybeAutoSend()
    {
        if (result == null || autoSendHandled) return;
        bool eligible = Rankable && NetworkMonitor.Shared.IsConnected;
        if (!eligible) return;   // not verified or not every section ran: nothing to send; offline: looked at again when the connection returns
        autoSendHandled = true;
        AutoSendUi.OnResult(eligible, alreadySent: submitted || submittingNow || record.ServerId is > 0, send: () => _ = Submit());
    }

    /// <summary>The outcome on screen is good news (ReviewPolicy.Pleased): the verdict, the server's "Faster than N%" line, a duel won.</summary>
    public bool Pleased => ReviewPolicy.Pleased(CurrentVerdict().State, ReviewPolicy.FasterThanPercent(highlights), duel?.Won);

    private async Task LoadStats(bool fresh)
    {
        bool countsRun = RunWords.Counted(record) && submitted;
        var s = await ModelStatsCache.Get(fresh);
        if (s != null || !NetworkMonitor.Shared.IsConnected) { stats = s; statsCountRun = countsRun; }
        statsLoaded = s != null;
        // the speed check's note ("your last benchmark was x% below the median …") follows the run just finished
        if (result != null && s != null)
        {
            var report = PcHealth.Assess(result, DeviceInfo.Model, s, MyHistory(), record, DeviceInfo.OsVersion);
            bool slower = report.Verdict is PcHealth.Verdict.Slower or PcHealth.Verdict.MuchSlower;
            SpeedCheckStore.LastHealth = slower && report.Percent is { } p ? new HealthNote(100 - p, PcHealth.Name(s)) : null;
        }
        Render();
    }

    private static List<BenchmarkRecord> MyHistory() =>
        BenchmarkHistoryStore.Shared.Records.Where(r => r.Version == BenchmarkScore.Version).ToList();

    private Verdict CurrentVerdict() => ResultVerdict.Of(Total, statsLoaded || stats != null ? ModelStatsCache.ForVerdict(stats) : null,
        statsCountRun, Model, highlights.FirstOrDefault(h => !string.IsNullOrWhiteSpace(h.Text))?.Text);

    // ── the screen ──

    private void Render()
    {
        var v = CurrentVerdict();
        var columns = new TwoColumns(Block(v), Details(v)) { Threshold = 940, LeftShare = 0.5 };
        var col = Ui.VStack(20, D.Header(onClose, "Your result"), columns);
        body.Content = D.Column(col, 1080, padTop: 20);
    }

    /// <summary>The design's first screen, in one column (at most 560 wide, centred): pill, score, headline, bar, card, buttons.</summary>
    private FrameworkElement Block(Verdict v)
    {
        var col = Ui.VStack(18);
        col.MaxWidth = 560;
        if (ResultWords.Pill(v.State, v.Pill) is { } pill)
            col.Children.Add(D.Pill(pill, D.Tone(v.Tone)).Align(HorizontalAlignment.Center));
        var score = new FitText(Ui.Text(Total.N0(), 72, D.Ink0, Forge.W.Bold, display: true, align: TextAlignment.Center)) { Max = 72, Min = 40, HorizontalAlignment = HorizontalAlignment.Center };
        col.Children.Add(Ui.VStack(0, score, Ui.Text("points", 16, D.Ink2, ui: true, align: TextAlignment.Center).Align(HorizontalAlignment.Center)));
        col.Children.Add(Headline(v));
        if (v.ShowsMedian && ModelStatsCache.ForVerdict(stats) is { } s)
            col.Children.Add(new VerdictBar(ResultGauge.Position(Total, s, v.ShowsBand), Model));
        col.Children.Add(SummaryCard(v));
        if (v.State == VerdictState.Below) col.Children.Add(WhyCard());
        if (duel is { } d)
        {
            var run = Showcase();
            col.Children.Add(DuelBlock.View(d, run.Device, () =>
            {
                AppTelemetry.LogChallengeSent("duel");
                ShareSheet.Run(run, ShareLinks.DuelText(run.Device, d.Opponent.DeviceModel, Total, d.Opponent.TotalScore, d.Won, run.Url));
            }));
        }
        col.Children.Add(Actions(v));
        return col;
    }

    /// <summary>
    /// What the run is against its model, in one centred line: the server's "Faster than N% of …" with the number in mint; else the server's first
    /// highlight; else words from the verdict. With nothing to compare with, what to do (or that it is comparing).
    /// </summary>
    private FrameworkElement Headline(Verdict v)
    {
        if (v.State == VerdictState.None)
            return D.Body(NetworkMonitor.Shared.IsConnected && !statsLoaded && stats == null ? $"Comparing with other {Model}s…" : v.Note ?? "", 16, D.Ink1)
                .Also(t => t.TextAlignment = TextAlignment.Center);
        var t = Ui.Text("", 24, D.Ink0, Forge.W.Bold, display: true, wrap: true, align: TextAlignment.Center);
        t.LineHeight = 30;
        t.LineStackingStrategy = LineStackingStrategy.BlockLineHeight;
        if (HeadlineLine() is { } line)
        {
            t.Inlines.Add(new System.Windows.Documents.Run(line.Before));
            t.Inlines.Add(new System.Windows.Documents.Run(line.Percent) { Foreground = D.Teal.Brush() });
            t.Inlines.Add(new System.Windows.Documents.Run(line.After));
        }
        else
        {
            string? own = v.State == VerdictState.Below ? null : FirstHighlight();
            var median = ModelStatsCache.ForVerdict(stats)?.Median ?? 0;
            t.Inlines.Add(new System.Windows.Documents.Run(own ?? ResultWords.Headline(v.State, Total, median, Model, v.Better, statsCountRun)));
        }
        return t;
    }

    private FasterLine? HeadlineLine() => FasterThanLine.Pick(highlights);
    private string? FirstHighlight() => highlights.FirstOrDefault(h => !string.IsNullOrWhiteSpace(h.Text))?.Text;

    /// <summary>The card under the bar: one plain sentence, the conditions in one quiet line, and the status row.</summary>
    private FrameworkElement SummaryCard(Verdict v)
    {
        var words = Ui.VStack(6);
        if (v.State != VerdictState.None)
            words.Children.Add(D.Label(ResultWords.Sentence(v.State, ShareLinks.Device, Model, v.Others, statsCountRun), 18, D.Ink0, Forge.W.Bold));
        bool normal = Flags == 0 && Complete;
        if (normal)
            words.Children.Add(D.Caption(ResultWords.Conditions(true, DeviceInfo.OsLabel(DeviceInfo.OsPlatform, record.OsVersion ?? DeviceInfo.OsVersion)), 13, D.Ink2));
        else if (!Complete && result is { NotYet.Count: > 0 } r)
            words.Children.Add(D.Caption($"Not run yet on Windows: {string.Join("; ", r.NotYet)}. Until every test runs, a run can't go to the rankings.", 13, D.Amber));
        else if (Flags != 0)
            words.Children.Add(D.Caption(ValidityNote(Flags), 13, D.Amber));
        var top = new Border { Child = words, Padding = new Thickness(18, 16, 18, 14) };
        var col = Ui.VStack(0);
        if (words.Children.Count > 0) { col.Children.Add(top); col.Children.Add(Ui.Line(D.Divider)); }
        col.Children.Add(StatusRow());
        return Ui.Box(col, D.Surface, 20, 0, D.Hair);
    }

    /// <summary>"Added to the rankings · Change": what happened to this run on the board, and the one action that goes with it.</summary>
    private FrameworkElement StatusRow()
    {
        bool autoSends = result != null && AutoSendUi.SendsByItself;
        var s = ResultStatus.Of(submitted, submittingNow, submitError != null, Complete, Flags == 0, NetworkMonitor.Shared.IsConnected, autoSends);
        string text = s.Text + (s.State == RankState.Sent && rank is > 0 ? $" · #{rank}" : "");
        var row = RankStatusRow.View(s, text, ChangeSetting, () => _ = Submit(), canSend: !submittingNow);
        if (submitted || submitError == null) return row;
        return Ui.VStack(0, row, D.Caption("⚠ " + submitError, 13, D.EmberText).Pad(18, 0, 18, 12));
    }

    /// <summary>Change: the switch lives on My PC.</summary>
    private void ChangeSetting()
    {
        onClose();
        Sheets.CloseAll();
        Nav.ToMyPc();
    }

    /// <summary>The detail the design moves below the first screen: what the run recorded, the server's other highlights, the sections, the tools.</summary>
    private FrameworkElement Details(Verdict v)
    {
        var col = Ui.VStack(16);
        col.MaxWidth = 720;
        col.Children.Add(D.Card(Ui.VStack(10, D.Title("What this run recorded", 17), D.Chips(RunWords.Chips(Flags, Complete, record.OsVersion ?? DeviceInfo.OsVersion))), 18));
        // the server's other highlights (the one that is the headline is not said twice)
        string said = HeadlineLine()?.Text ?? (v.State == VerdictState.Below ? "" : FirstHighlight() ?? "");
        var lines = highlights.Where(h => !string.IsNullOrWhiteSpace(h.Text) && h.Text != said).Take(2).ToList();
        if (lines.Count > 0)
        {
            var hl = Ui.VStack(8);
            for (int i = 0; i < lines.Count; i++)
                hl.Children.Add(D.Row(10, Ui.Text(i == 0 ? "★" : "↗", 14, D.Teal, Forge.W.Bold), D.Body(lines[i].Text, 15, D.Ink0).Grow()));
            col.Children.Add(hl);
        }
        var sections = result != null ? SectionScores.Of(result) : record.Sections();
        var ran = SectionScores.Keys.Where(k => sections[k] > 0).ToList();
        var withMedian = ran.Select(k => (key: k, score: sections[k], median: ModelStatsCache.SectionMedian(stats, k))).Where(x => x.median != null).ToList();
        var card = Ui.VStack(14);
        if (v.Others > 0 && withMedian.Count > 0)
        {
            card.Children.Add(D.Title("Each part against a typical " + Model));
            card.Children.Add(SectionBars.Diverging(withMedian.Select(x => (x.key, x.score, x.median!.Value)).ToList()));
            card.Children.Add(D.Caption("Teal to the right is faster than a typical unit, amber to the left slower.", 12, D.Ink2));
        }
        else
        {
            card.Children.Add(D.Title($"Each part against the {BenchmarkScore.RefPoints.N0()}-point reference"));
            card.Children.Add(SectionBars.Plain(ran.Select(k => (k, sections[k])).ToList()));
            card.Children.Add(D.Caption(v.State == VerdictState.First
                ? $"No other {Model} is on the board yet, so each part is shown against the reference device (dashed)."
                : "The dashed line is the reference device's score for each part.", 12, D.Ink2));
        }
        col.Children.Add(D.Card(card));
        col.Children.Add(Tools());
        if (result != null && DetailCards(result).Any())   // no toggle that opens nothing
        {
            col.Children.Add(D.Secondary(detailsOpen ? "Hide the test details" : "Show every test's numbers", () => { detailsOpen = !detailsOpen; Render(); }, height: 48));
            if (detailsOpen) foreach (var c in DetailCards(result)) col.Children.Add(c);
        }
        return col;
    }

    /// <summary>The run's other tools: present it full screen, export it, copy the report, its PC check.</summary>
    private FrameworkElement Tools()
    {
        var wrap = new WrapPanel();
        void Add(Button b) { b.Margin = new Thickness(0, 0, 8, 8); wrap.Children.Add(b); }
        Add(D.Small("Share", Share));
        Add(D.Small("Present", () => PresentWindow.Open(Showcase())));
        if (result != null)
        {
            Add(D.Small("Export CSV", () => ShareSheet.SaveCsv(ShareLinks.CsvFileName(false, PcHealth.Name(), record.Timestamp), RunCsv.Benchmark(result))));
            Button? copy = null;
            copy = D.Small("Copy report", () =>
            {
                Clipboard.SetText(BenchmarkReport.Text(result, record.Timestamp.ToString("yyyy-MM-dd HH:mm", System.Globalization.CultureInfo.InvariantCulture)));
                copy!.Content = Ui.Text("Copied", 14, D.Teal, Forge.W.Bold, display: true);
            });
            Add(copy);
        }
        if (Rankable)
            Add(D.Small($"{ShareLinks.Device} check", () => CertificateView.Open(record, stats, result != null ? PcHealth.Parts(result) : null,
                () => Submit(), statsCountRun), D.Ice));
        return wrap;
    }

    /// <summary>See rankings (the one mint button) and Challenge a friend; below typical, Fix and re-test is the mint one and See rankings the outline.</summary>
    private FrameworkElement Actions(Verdict v)
    {
        var col = Ui.VStack(12);
        var share = Icons.Of(Icons.Share, D.Ink0, 22, 1.8);
        if (v.State == VerdictState.Below)
        {
            col.Children.Add(D.Primary("Fix and re-test", onRetest));
            col.Children.Add(D.Secondary("See rankings", onRankings));
        }
        else
        {
            col.Children.Add(D.Primary("See rankings", onRankings));
            col.Children.Add(D.Secondary(Rankable ? "Challenge a friend" : "Share result", () => _ = Challenge(), enabled: !submittingNow, icon: share));
        }
        return col.Pad(0, 6, 0, 0);
    }

    // ── why it's slower ──

    /// <summary>
    /// What slowed the run, from what it recorded (power saving, a warm start, the charger, a busy window) and PC Health's comparison
    /// with other units, each with the fix the app has: Windows' power settings, the speed check, or a re-test.
    /// </summary>
    private FrameworkElement WhyCard()
    {
        var rows = new List<UIElement>();
        int f = Flags;
        if ((f & BenchFlag.EnvCapped) != 0)
            rows.Add(Cause("Power saving was on", "Battery saver or Best power efficiency slows the processor.",
                D.Small("Power settings", () => D.Open(SpeedMath.PowerSettingsUri), D.Amber)));
        if ((f & (BenchFlag.WarmStarted | BenchFlag.CooldownTimeout)) != 0)
            rows.Add(Cause("Started warm", $"The {ShareLinks.Device} was still warm or busy when the run began. The next run waits for it to cool first.",
                D.Small("Re-test", onRetest, D.Amber)));
        if ((f & BenchFlag.PowerEvent) != 0)
            rows.Add(Cause("The charger was plugged or unplugged", "A laptop's speed limits change with it, so the run was measured at two speeds.",
                D.Small("Re-test", onRetest, D.Amber)));
        if ((f & BenchFlag.Interference) != 0)
            rows.Add(Cause("Another app was busy or in front", "Keep ThermoHammer in front and close other apps while it measures.",
                D.Small("Re-test", onRetest, D.Amber)));
        if (result != null && stats != null)
        {
            var report = PcHealth.Assess(result, DeviceInfo.Model, stats, MyHistory(), record, DeviceInfo.OsVersion);
            foreach (var x in report.Findings.Where(x => x.Severity >= 1 && x.Kind != "flags"))
                rows.Add(Cause(x.Kind switch
                {
                    "heat" => "Graphics ran slower than other units",
                    "busy" => "The processor was held back",
                    "storage" => "Storage is slower than other units",
                    "web" => "The browser tests were slow",
                    "video" => "Video played in software",
                    "export" => "Video export was slow",
                    "own" => $"Below this {ShareLinks.Device}'s best run",
                    _ => "Slower than other units",
                }, x.Text, x.Kind is "busy" or "heat" ? D.Small("Find my lost speed", SpeedCheckView.Open, D.Amber) : null));
        }
        if (rows.Count == 0)
            rows.Add(Cause("We couldn't spot a cause", $"Heat, a busy background app or wear can all slow a {ShareLinks.Device}.",
                D.Small("Re-test", onRetest, D.Amber)));
        var col = Ui.VStack(14, D.Title("Why it's slower", 17));
        col.Children.Add(D.Rows(rows));
        return D.Card(col, 20, D.Amber.WithAlpha(0.4));
    }

    private static FrameworkElement Cause(string title, string text, Button? fix)
    {
        var words = Ui.VStack(4, D.Title(title), D.Caption(text, 13));
        return fix == null ? words : D.Row(14, words.Grow(), fix);
    }

    // ── submit, share ──

    /// <summary>Submits the run (Add to rankings, Challenge a friend, the PC check) — once at a time; true when it reached the board.</summary>
    private Task<bool> Submit() => submitting is { IsCompleted: false } busy ? busy : submitting = SubmitNow();

    private async Task<bool> SubmitNow()
    {
        if (submitted) return true;
        if (!Rankable || !NetworkMonitor.Shared.IsConnected) return false;
        submittingNow = true;
        submitError = null;
        Render();
        try
        {
            var r = await BenchmarkUpload.Submit(record);
            record.Submitted = true;
            if (r.Id > 0) record.ServerId = r.Id;
            BenchmarkHistoryStore.Shared.MarkSubmitted(record.Id, r.Id);
            rank = r.Rank;
            highlights = r.Highlights ?? [];
            duel = r.Duel;
            submitted = true;
            _ = LoadStats(fresh: true);   // the model's statistics now count this run
            return true;
        }
        catch (Exception e)
        {
            submitError = e.Message;
            return false;
        }
        finally
        {
            submittingNow = false;
            Render();
        }
    }

    /// <summary>Challenge a friend: the run's own page is the challenge, so a rankable run goes to the board first; otherwise the card alone.</summary>
    private async Task Challenge()
    {
        if (Rankable && !submitted && NetworkMonitor.Shared.IsConnected && !await Submit()) return;
        if (Rankable) AppTelemetry.LogChallengeSent("result");
        Share();
    }

    /// <summary>The share card; right after the submit its text carries the first highlight, or else the rank.</summary>
    private void Share() => ShareSheet.Run(Showcase());

    private ShowcaseRun Showcase()
    {
        var run = result != null
            ? ShowcaseRun.ForResult(result, record, rank, highlights.FirstOrDefault(h => !string.IsNullOrWhiteSpace(h.Inline))?.Inline)
            : ShowcaseRun.ForRecord(record, rank);
        var v = CurrentVerdict();
        return run with { Pill = v.Pill, PillTone = v.Tone, Note = highlights.FirstOrDefault(h => !string.IsNullOrWhiteSpace(h.Text))?.Text };
    }

    internal static string ValidityNote(int flags)
    {
        var notes = new List<string>();
        if ((flags & BenchFlag.PowerEvent) != 0) notes.Add("the charger was plugged or unplugged during the run");
        if ((flags & BenchFlag.EnvCapped) != 0) notes.Add("battery saver or best power efficiency was on");
        if ((flags & (BenchFlag.CooldownTimeout | BenchFlag.WarmStarted)) != 0) notes.Add("started warm");
        if ((flags & BenchFlag.Interference) != 0) notes.Add("another window was in front during the run, or the PC was busy");
        return notes.Count == 0 ? "Unverified." : "Unverified: " + string.Join(", ", notes) + ".";
    }

    // ── every test's numbers ──

    private static IEnumerable<FrameworkElement> DetailCards(BenchmarkResult result)
    {
        if (result.Cpu is { } cpu) foreach (var t in CpuTests.All) yield return CpuCard(t, cpu);
        if (result.Mem is { } mem) foreach (var c in MemCards(mem)) yield return c;
        foreach (var g in result.Gpu) yield return GpuCard(g, result);
        if (result.Ux is { } ux) foreach (var c in UxCards(ux)) yield return c;
        if (result.Ai is { } ai) foreach (var c in AiCards(ai)) yield return c;
    }

    private static FrameworkElement Card(string label, string title, int points, Color accent, params UIElement[] content)
    {
        var head = Ui.HStack(8,
            Ui.VStack(6, D.Row(8, D.Dot(accent), D.Eyebrow(label)), D.Title(RunWords.Nice(title))).Grow(),
            Ui.VStack(0, D.Mono(points.N0(), 18, D.Ink0, Forge.W.Bold, TextAlignment.Right), D.Mono("points", 11, D.Ink2, align: TextAlignment.Right)));
        var col = Ui.VStack(10, head);
        foreach (var c in content) col.Children.Add(c);
        return D.Card(col, 16);
    }

    private static FrameworkElement Metric(string label, string value, Color? color = null) =>
        Ui.VStack(3, D.Mono(value, 15, color ?? D.Ink0, Forge.W.Bold), D.Mono(label, 10, D.Ink2));

    private static FrameworkElement Metrics(params FrameworkElement[] m)
    {
        var row = Ui.HStack(8);
        for (int i = 0; i < m.Length; i++) { if (i > 0) row.Children.Add(Ui.Spacer()); row.Children.Add(m[i]); }
        return row;
    }

    private static FrameworkElement Note(string text, Color? color = null) => D.Caption(text, 12, color ?? D.Ink2);

    private static FrameworkElement CpuCard(CpuTest t, CpuResult cpu)
    {
        var run = cpu.Runs.FirstOrDefault(r => r.Test == t);
        return Card($"CPU test {t.Number()}{(t.MultiCore() ? " · all cores" : "")}", t.Title(), cpu.Points(t), BenchColor.Cpu,
            Note(run == null ? "not run" : string.Join("  ·  ", run.Rates.Select(r => $"{r.name} {(r.rate < 100 ? r.rate.F(1) : r.rate.N0())}")) + "  ops/s", Forge.Ink1));
    }

    private static IEnumerable<FrameworkElement> MemCards(MemResult m)
    {
        yield return Card("Memory test 1", "RAM", m.RamPoints, BenchColor.Mem, Metrics(
            Metric("Read GB/s", m.Ram.Read.F(1)), Metric("Write GB/s", m.Ram.Write.F(1)), Metric("Copy GB/s", m.Ram.Copy.F(1)),
            Metric("Latency ns", m.Ram.LatencyNs.F(0))),
            Note("Every core streaming a buffer far bigger than the caches; latency is one random access."));
        yield return Card("Memory test 2", "Storage", m.StoragePoints, BenchColor.Mem,
            Metrics(Metric("Sequential read MB/s", m.Storage.SeqRead.N0()), Metric("Sequential write MB/s", m.Storage.SeqWrite.N0())),
            Metrics(Metric("Random read IOPS", m.Storage.RandomRead.N0()), Metric("Random write IOPS", m.Storage.RandomWrite.N0())),
            Note($"{m.Storage.FileMb} MB test file, deleted afterwards. 4 MB sequential blocks; random 4 KB blocks from 4 threads. " +
                 (m.Storage.Direct ? "Unbuffered I/O: every transfer reached the drive." : "Windows cached the reads.")));
        yield return Card("Memory test 3", "Database", m.DbPoints, BenchColor.Mem, Metrics(
            Metric("Messages saved/s", m.Db.Insert.N0()), Metric("Marked read/s", m.Db.Update.N0()), Metric("Chats opened/s", m.Db.Query.N0())),
            Note("SQLite like a messaging app, with Windows' own SQLite (WAL, synchronous NORMAL): 20,000 messages, each save its own transaction, each chat its latest 30 messages."));
    }

    private static FrameworkElement UxCard(UxTest t, int points, params UIElement[] content) =>
        Card($"Everyday test {t.Number()}", t.Title(), points, BenchColor.Ux(t), content);

    /// <summary>One clip or export: its rate, what it is, how it ran — a column of equal width, so four never run together.</summary>
    private static FrameworkElement CodecMetric(string value, string name, string how, bool ok)
    {
        var c = Ui.VStack(2, D.Mono(value, 15, ok ? D.Ink0 : D.EmberText, Forge.W.Bold), D.Mono(name, 10, D.Ink2), D.Mono(how, 10, ok ? D.Ink1 : D.EmberText));
        return c;
    }

    private static FrameworkElement CodecRow(IEnumerable<FrameworkElement> items, int pad = 0)
    {
        var g = new Grid();
        int n = 0;
        foreach (var i in items) { g.ColumnDefinitions.Add(new ColumnDefinition()); Grid.SetColumn(i, n++); g.Children.Add(i); }
        for (; n < pad; n++) g.ColumnDefinitions.Add(new ColumnDefinition());
        return g;
    }

    /// <summary>Codec rows × 4K30 … 8K240: ✓ real time with 10 % to spare, – too slow, ✗ can't, · not tested.</summary>
    private static FrameworkElement GridTable(List<(string name, VideoGrid.Cell[] cells)> rows, Color accent)
    {
        var g = new Grid { Margin = new Thickness(0, 4, 0, 0) };
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(44) });
        foreach (var _ in VideoGrid.Tiers) g.ColumnDefinitions.Add(new ColumnDefinition());
        for (int r = 0; r <= rows.Count; r++) g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        for (int i = 0; i < VideoGrid.Tiers.Length; i++)
        {
            var t = D.Mono(VideoGrid.Tiers[i].Label, 10, D.Ink2, align: TextAlignment.Center);
            Grid.SetColumn(t, i + 1);
            g.Children.Add(t);
        }
        for (int r = 0; r < rows.Count; r++)
        {
            var name = D.Mono(rows[r].name, 11, D.Ink1, Forge.W.Bold);
            Grid.SetRow(name, r + 1);
            g.Children.Add(name);
            for (int i = 0; i < rows[r].cells.Length; i++)
            {
                var c = rows[r].cells[i];
                var color = c == VideoGrid.Cell.Yes ? accent : c == VideoGrid.Cell.Unsupported ? D.EmberText : c == VideoGrid.Cell.No ? D.Ink2 : D.Ink2.WithAlpha(0.5);
                var t = Ui.Text(c.Mark(), 11, color, Forge.W.Black, align: TextAlignment.Center);
                Grid.SetRow(t, r + 1); Grid.SetColumn(t, i + 1);
                g.Children.Add(t);
            }
        }
        return g;
    }

    private static IEnumerable<FrameworkElement> UxCards(UxResult ux)
    {
        var missing = D.EmberText;
        yield return UxCard(UxTest.Web, ux.WebPoints, ux.Web is { } w
            ? Metrics(Metric("Layout", w.Layout.F(0)), Metric("Canvas", w.Canvas.F(0)), Metric("CSS", w.Css.F(0)), Metric("SVG", w.Svg.F(0)), Metric("JS ops/s", w.Js.F(0), Forge.Ink1))
            : Note("The browser test didn't finish on this PC.", Forge.Ink1));
        yield return UxCard(UxTest.Scroll, ux.ScrollPoints, ux.Scroll is { } sc
            ? Metrics(Metric("Speed held px/s", sc.Speed.N0()), Metric("Dropped frames", $"{sc.DroppedPct:0.0}%", Forge.Ink1))
            : Note("The scrolling test didn't finish on this PC.", Forge.Ink1));
        yield return UxCard(UxTest.Gallery, ux.GalleryPoints, ux.Gallery is { } ga
            ? Metrics(Metric("JPEG MP/s", ga.Jpeg.F(1)), Metric("WebP MP/s", ga.Webp.F(1)), Metric("AVIF MP/s", ga.Avif > 0 ? ga.Avif.F(1) : "—", ga.Avif > 0 ? Forge.Ink0 : missing))
            : Note("The gallery test didn't finish on this PC.", Forge.Ink1));
        yield return UxCard(UxTest.Photo, ux.PhotoPoints, Metric("Megapixels edited per second", ux.PhotoMps.F(1)),
            Note("Fisheye lens, blur, portrait bokeh, sharpening and a colour grade on a 12 MP photo, on the GPU."));
        var video = new List<UIElement>();
        if (ux.Video is { } v)
        {
            foreach (bool k8 in new[] { false, true })
                video.Add(CodecRow(v.Codecs.Where(c => c.Clip.K8() == k8).Select(c =>
                    CodecMetric(c.Fps > 0 ? c.Fps.F(0) : "—", $"{c.Clip.Res()} {c.Clip.Codec().Short()}", c.Fps > 0 ? (c.Hardware ? "hardware" : "software") : "n/a", c.Fps > 0)), pad: 4));
            video.Add(GridTable(Enum.GetValues<VideoCodec>().Select(c => (c.Short(), VideoGrid.Playback(v, c))).ToList(), BenchColor.Ux(UxTest.Video)));
            foreach (var c in v.Codecs.Where(c => c.Error != null)) video.Add(Note($"{c.Clip.Label()}: {c.Error}", missing));
        }
        video.Add(Note("Frames per second decoding each clip flat out (an unsupported one 0); 4K counts three quarters, 8K one. The grid: what plays in real time with 10 % to spare."));
        yield return UxCard(UxTest.Video, ux.VideoPoints, video.ToArray());
        var export = new List<UIElement>();
        if (ux.Export is { } e)
        {
            export.Add(CodecRow(e.Jobs.Select(j =>
            {
                bool ok = j.Fps > 0 && j.Psnr >= UxScore.MinPsnr;
                return CodecMetric(j.Fps > 0 ? j.Fps.F(0) : "—", $"{j.Job.Res()} {j.Job.Label()}",
                    j.Fps <= 0 ? "n/a" : (j.Hardware ? "hardware · " : "software · ") + (ok ? $"{j.Psnr:0.0} dB" : $"low {j.Psnr:0.0} dB"), ok);
            })));
            export.Add(GridTable(new[] { VideoCodec.Avc, VideoCodec.Hevc, VideoCodec.Av1 }.Select(c => (c.Short(), VideoGrid.Export(e, c))).ToList(), BenchColor.Ux(UxTest.Export)));
            foreach (var j in e.Jobs.Where(j => j.Error != null)) export.Add(Note($"{j.Job.Res()} {j.Job.Label()}: {j.Error}", missing));
        }
        export.Add(Note($"Frames per second exporting a graded edit; each export is decoded again and compared with what went in — below {(int)UxScore.MinPsnr} dB it doesn't count."));
        yield return UxCard(UxTest.Export, ux.ExportPoints, export.ToArray());
        yield return UxCard(UxTest.Qr, ux.QrPoints, ux.Qr is { } q
            ? [Metrics(Metric("Scans/s (zxing-cpp)", q.Rate.F(1)), Metric("Missed", q.Missed.ToString(), q.Missed > 0 ? missing : Forge.Ink1)),
               Note("zxing-cpp scans 32 camera-like frames on one thread; Windows has no scanner of its own to compare with.")]
            : [Note("The QR test didn't finish on this PC.", Forge.Ink1)]);
        if (ux.Error != null) yield return Note($"UX: {ux.Error}", missing);
    }

    private static IEnumerable<FrameworkElement> AiCards(AiResult ai)
    {
        var missing = D.EmberText;
        // the phones run INT8 everywhere; here the CPU runs the INT8 models and the GPU (DirectML) their float16 conversion — each row says which
        yield return Card("AI · 6 models · INT8 / FP16", "CPU · GPU", ai.Score, BenchColor.Ai,
            Metrics(AiTests.Scored.Select(a => { int pts = ai.AccelScore(a); return Metric($"{a.Label()} {a.Precision()} points", pts > 0 ? pts.N0() : "—", pts > 0 ? Forge.Ink0 : missing); }).ToArray()),
            Note("The CPU runs the 8-bit (INT8) models; the GPU runs the same models as float16 through DirectML, with the weights dequantized — as the phones' GPU delegates do."),
            Note("The CPU and the GPU count half each. The NPU isn't scored: no NPU runtime reaches every device."));
        foreach (var t in AiTests.All)
        {
            var col = Ui.VStack(10,
                Ui.VStack(6, D.Row(8, D.Dot(D.Ai), D.Eyebrow($"AI test {t.Number()}")), D.Title(RunWords.Nice(t.Title())), D.Mono(t.Model(), 11, D.Ink2)),
                Metrics(AiTests.Scored.Select(a =>
                {
                    double ips = ai.Ips(t, a);
                    return Metric($"{a.Label()} {a.Precision()} inferences/s", ips > 0 ? (ips < 100 ? ips.F(1) : ips.N0()) : "—", ips > 0 ? Forge.Ink0 : missing);
                }).ToArray()));
            // why an accelerator has no number here. A PC without an NPU says so once, on the summary above; any other
            // reason — a wrong answer, a failure, a crash before — belongs to its model
            foreach (var run in ai.Runs.Where(r => r.Test == t && r.Error != null && !(r.Accel == AiAccel.Npu && r.Error == ai.NpuProblem)))
                col.Children.Add(Note($"{run.Accel.Label()}: {run.Error}", missing));
            yield return D.Card(col, 16);
        }
    }

    private static FrameworkElement GpuCard(GpuTestResult g, BenchmarkResult result) => Card($"Graphics test {g.Test.Number()}", g.Test.Title(), g.Points, BenchColor.Gpu(g.Test),
        g.Supported
            ? Metrics(Metric("Average fps", g.AvgFps.F(1)), Metric("1% low fps", g.LowFps.F(1)), Metric("Stability", $"{g.StabilityPct:0}%"), Metric("Frames", g.Frames.ToString()))
            : Note($"Not run: {result.RayTracingProblem ?? "the GPU has no ray tracing"} — 0 points."));
}
