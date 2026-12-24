using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using ThermoHammer.Engine;
using ThermoHammer.Engine.Ai;
using ThermoHammer.Engine.Ux;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// RESULT — one question: "is my PC fine?". The first screen is the answer: the
// score inside its gauge (where it falls among the same model), "Running
// normally" and one line under it, what became of the run in the rankings, See
// rankings and Challenge a friend. Beside it (under it on a narrow window): the
// parts next to a typical unit, the server's other highlights and everything
// else the run offers — share, present, export, report, PC check, every test's
// numbers. The same screen shows an earlier run from My PC or Home.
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
        var columns = new TwoColumns(Block(v), Details(v)) { Threshold = 940, LeftShare = 0.47, Gap = 32 };
        var col = Ui.VStack(14, D.Header(onClose, "Your result"), columns);
        body.Content = D.Column(col, 1080, padTop: 20);
    }

    /// <summary>The first screen, in one column (at most 560 wide, centred): the gauge and its words, why it's slower, the status card, the buttons.</summary>
    private FrameworkElement Block(Verdict v)
    {
        var col = Ui.VStack(16);
        col.MaxWidth = 560;
        col.Children.Add(Hero(v));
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
        col.Children.Add(D.ListCard(StatusRow()));
        col.Children.Add(Actions(v));
        return col;
    }

    /// <summary>
    /// The score inside its gauge (without one to compare with: the score alone), what it means in two or three words, and one line: the server's
    /// "Faster than N% of …" with the number in green, its first highlight, or words from the verdict. What the run recorded about itself is
    /// here only when it hurt the score.
    /// </summary>
    private FrameworkElement Hero(Verdict v)
    {
        bool below = v.State == VerdictState.Below;
        var score = Ui.VStack(0,
            new FitText(Ui.Text(Total.N0(), 64, D.Ink0, Forge.W.Bold, display: true, align: TextAlignment.Center)) { Max = 64, Min = 40, HorizontalAlignment = HorizontalAlignment.Center },
            Ui.Text("points", 16, D.Ink1, Forge.W.Medium, ui: true).Align(HorizontalAlignment.Center));
        var col = Ui.VStack(0);
        if (v.ShowsMedian && ModelStatsCache.ForVerdict(stats) is { } s)
            col.Children.Add(new SpeedGauge(ResultGauge.Position(Total, s, v.ShowsBand), Model, below, score).Pad(0, 10, 0, 20));
        else col.Children.Add(score.Pad(0, 40, 0, 26));
        if (v.State == VerdictState.None && NetworkMonitor.Shared.IsConnected && !statsLoaded && stats == null)
            col.Children.Add(D.Row(10, new Spinner(D.Mint, 20), D.Body($"Comparing with other {Model}s…", 17)).Align(HorizontalAlignment.Center));
        else
        {
            if (ResultWords.Pill(v.State, v.Pill) is { } words) col.Children.Add(D.H1(words, 30, align: TextAlignment.Center).Pad(0, 0, 0, 5));
            col.Children.Add(Line(v, below));
        }
        string? hurt = !Complete && result is { NotYet.Count: > 0 } r
            ? $"Not run yet on Windows: {string.Join("; ", r.NotYet)}. Until every test runs, a run can't go to the rankings."
            : Flags != 0 ? ValidityNote(Flags) : null;
        if (hurt != null) col.Children.Add(D.Body(hurt, 15, D.Amber, TextAlignment.Center).Pad(0, 8, 0, 0));
        return Glow.Behind(col.Pad(0, 0, 0, 10), 250, 140, below ? 0.07 : 0.20);
    }

    private FrameworkElement Line(Verdict v, bool below)
    {
        var t = D.Body("", 17, align: TextAlignment.Center);
        if (v.State is not (VerdictState.Normal or VerdictState.Fastest or VerdictState.Below))
        {
            t.Text = v.State == VerdictState.None ? v.Note ?? "" : ResultWords.Sentence(v.State, ShareLinks.Device, Model, v.Others, statsCountRun);
            return t;
        }
        if (HeadlineLine() is { } line)
        {
            t.Inlines.Add(new System.Windows.Documents.Run(line.Before));
            t.Inlines.Add(new System.Windows.Documents.Run(line.Percent) { Foreground = (below ? D.Amber : D.Teal).Brush() });
            t.Inlines.Add(new System.Windows.Documents.Run(line.After));
            return t;
        }
        string? own = below ? null : FirstHighlight();
        t.Text = own ?? ResultWords.Headline(v.State, Total, ModelStatsCache.ForVerdict(stats)?.Median ?? 0, Model, v.Better, statsCountRun);
        return t;
    }

    private FasterLine? HeadlineLine() => FasterThanLine.Pick(highlights);
    private string? FirstHighlight() => highlights.FirstOrDefault(h => !string.IsNullOrWhiteSpace(h.Text))?.Text;

    /// <summary>"Added to the rankings · Change": what happened to this run on the board, and the one action that goes with it.</summary>
    private FrameworkElement StatusRow()
    {
        bool autoSends = result != null && AutoSendUi.SendsByItself;
        var s = ResultStatus.Of(submitted, submittingNow, submitError != null, Complete, Flags == 0, NetworkMonitor.Shared.IsConnected, autoSends);
        string text = s.Text + (s.State == RankState.Sent && rank is > 0 ? $" · #{rank}" : "");
        return RankStatusRow.View(s, text, ChangeSetting, () => _ = Submit(), canSend: !submittingNow, error: submitted ? null : submitError);
    }

    /// <summary>Change: the switch lives on My PC.</summary>
    private void ChangeSetting()
    {
        onClose();
        Sheets.CloseAll();
        Nav.ToMyPc();
    }

    /// <summary>What stands beside the first screen: the sections, the server's other highlights, and the run's tools and tests.</summary>
    private FrameworkElement Details(Verdict v)
    {
        var col = Ui.VStack(16);
        col.MaxWidth = 720;
        var sections = result != null ? SectionScores.Of(result) : record.Sections();
        var ran = SectionScores.Keys.Where(k => sections[k] > 0).ToList();
        var withMedian = ran.Select(k => (key: k, score: sections[k], median: ModelStatsCache.SectionMedian(stats, k))).Where(x => x.median != null).ToList();
        FrameworkElement Head(string text, string? right) =>
            D.Row(12, D.Eyebrow(text, D.Ink1, 15).Grow(), right != null ? D.Eyebrow(right, D.Ink1, 15) : null).Pad(0, 0, 0, 4);
        if (v.Others > 0 && withMedian.Count > 0)
            col.Children.Add(D.Card(Ui.VStack(0, Head("Next to a typical " + Model, null),
                SectionBars.Diverging(withMedian.Select(x => (x.key, x.score, x.median!.Value)).ToList()))));
        else if (ran.Count > 0)
        {
            var rows = ran.Select(k => (k, sections[k])).ToList();
            col.Children.Add(D.Card(Ui.VStack(0, Head("Each part", $"Full bar {SectionBars.FullBar(rows).N0()}"), SectionBars.Plain(rows))));
        }
        // the server's other highlights (the one that is the headline is not said twice)
        string said = HeadlineLine()?.Text ?? (v.State == VerdictState.Below ? "" : FirstHighlight() ?? "");
        var lines = highlights.Where(h => !string.IsNullOrWhiteSpace(h.Text) && h.Text != said).Take(2).ToList();
        if (lines.Count > 0)
        {
            var hl = Ui.VStack(12);
            for (int i = 0; i < lines.Count; i++)
                hl.Children.Add(D.Row(14, D.IconCircle(i == 0 ? Icons.Star : Icons.Arrow, D.Teal), D.Label(lines[i].Text, 16).Grow()));
            col.Children.Add(D.Card(hl));
        }
        col.Children.Add(Tools());
        if (detailsOpen && result != null) foreach (var c in DetailCards(result)) col.Children.Add(c);
        return col;
    }

    /// <summary>"More about this run": every test, share, present, export, the report, its PC check, and what the run recorded.</summary>
    private FrameworkElement Tools()
    {
        var rows = new List<UIElement?> { D.Title("More about this run").Pad(14, 14, 14, 8) };
        if (result != null && DetailCards(result).Any())   // no row that opens nothing
            rows.Add(D.ListRow(Icons.List, D.Ink1, detailsOpen ? "Hide the tests" : "Every test", "What each test measured",
                () => { detailsOpen = !detailsOpen; Render(); }, chevron: detailsOpen ? Icons.ChevronUp : Icons.ChevronDown));
        rows.Add(D.ListRow(Icons.Share, D.Ink1, "Share result", "A picture of this run", Share));
        rows.Add(D.ListRow(Icons.Present, D.Ink1, "Present", "Full screen, for a camera or a reviewer", () => PresentWindow.Open(Showcase())));
        if (result != null)
        {
            rows.Add(D.ListRow(Icons.Download, D.Ink1, "Export CSV", "Every number of every test",
                () => ShareSheet.SaveCsv(ShareLinks.CsvFileName(false, PcHealth.Name(), record.Timestamp), RunCsv.Benchmark(result))));
            Button? copy = null;
            var done = Ui.Text("Copied", 15, D.Teal, Forge.W.Bold, ui: true);
            done.Visibility = Visibility.Hidden;
            copy = D.ListRow(Icons.Copy, D.Ink1, "Copy report", "The full text report", () =>
            {
                Clipboard.SetText(BenchmarkReport.Text(result, record.Timestamp.ToString("yyyy-MM-dd HH:mm", System.Globalization.CultureInfo.InvariantCulture)));
                done.Visibility = Visibility.Visible;
            }, end: done);
            rows.Add(copy);
        }
        if (Rankable)
            rows.Add(D.ListRow(Icons.Shield, D.Ice, $"{ShareLinks.Device} check", $"A report for selling this {ShareLinks.Device}",
                () => CertificateView.Open(record, stats, result != null ? PcHealth.Parts(result) : null, () => Submit(), statsCountRun)));
        rows.Add(D.Chips(RunWords.Chips(Flags, Complete, record.OsVersion ?? DeviceInfo.OsVersion)).Pad(14, 14, 8, 8));
        return D.ListCard([.. rows]);
    }

    /// <summary>See rankings (the ink button) and, quieter, Challenge a friend — or, below typical, Fix and re-test.</summary>
    private FrameworkElement Actions(Verdict v)
    {
        var second = v.State == VerdictState.Below
            ? D.Quiet("Fix and re-test", onRetest)
            : D.Quiet(Rankable ? "Challenge a friend" : "Share result", () => _ = Challenge(), enabled: !submittingNow);
        return Ui.VStack(6, D.Primary("See rankings", onRankings), second).Pad(0, 4, 0, 0);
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
            rows.Add(Cause(Icons.Battery, "Power saving was on", "Battery saver or Best power efficiency slows the processor.",
                D.Small("Power settings", () => D.Open(SpeedMath.PowerSettingsUri), D.Amber)));
        if ((f & (BenchFlag.WarmStarted | BenchFlag.CooldownTimeout)) != 0)
            rows.Add(Cause(Icons.Thermometer, "Started warm", $"The {ShareLinks.Device} was still warm or busy when the run began. The next run waits for it to cool first.",
                D.Small("Re-test", onRetest, D.Amber)));
        if ((f & BenchFlag.PowerEvent) != 0)
            rows.Add(Cause(Icons.Battery, "The charger was plugged or unplugged", "A laptop's speed limits change with it, so the run was measured at two speeds.",
                D.Small("Re-test", onRetest, D.Amber)));
        if ((f & BenchFlag.Interference) != 0)
            rows.Add(Cause(Icons.Sensors, "Another app was busy or in front", "Keep ThermoHammer in front and close other apps while it measures.",
                D.Small("Re-test", onRetest, D.Amber)));
        if (result != null && stats != null)
        {
            var report = PcHealth.Assess(result, DeviceInfo.Model, stats, MyHistory(), record, DeviceInfo.OsVersion);
            foreach (var x in report.Findings.Where(x => x.Severity >= 1 && x.Kind != "flags"))
                rows.Add(Cause(Icons.Alert, x.Kind switch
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
            rows.Add(Cause(Icons.Alert, "We couldn't spot a cause", $"Heat, a busy background app or wear can all slow a {ShareLinks.Device}.",
                D.Small("Re-test", onRetest, D.Amber)));
        return D.Card(Ui.VStack(14, D.Eyebrow("Why it's slower", D.Ink1, 15), D.Rows(rows)));
    }

    private static FrameworkElement Cause(string icon, string title, string text, Button? fix) =>
        D.Row(14, D.IconCircle(icon, D.Amber), Ui.VStack(1, D.Title(title, 16), D.Body(text)).Grow(), fix);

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
            Ui.VStack(4, D.Row(8, D.Dot(accent), D.Eyebrow(label, D.Ink1)), D.Title(RunWords.Nice(title))).Grow(),
            Ui.VStack(0, D.Mono(points.N0(), 20, D.Ink0, Forge.W.Bold, TextAlignment.Right), D.Mono("points", 13, D.Ink1, Forge.W.Regular, TextAlignment.Right)));
        var col = Ui.VStack(12, head);
        foreach (var c in content) col.Children.Add(c);
        return D.Card(col);
    }

    private static FrameworkElement Metric(string label, string value, Color? color = null) =>
        Ui.VStack(2, D.Mono(value, 17, color ?? D.Ink0, Forge.W.Bold), D.Caption(label, 13));

    /// <summary>Measurements side by side in equal columns; a long label wraps in its own.</summary>
    private static FrameworkElement Metrics(params FrameworkElement[] m)
    {
        var g = new Grid();
        for (int i = 0; i < m.Length; i++)
        {
            g.ColumnDefinitions.Add(new ColumnDefinition());
            Grid.SetColumn(m[i], i);
            m[i].Margin = new Thickness(0, 0, i < m.Length - 1 ? 10 : 0, 0);
            g.Children.Add(m[i]);
        }
        return g;
    }

    private static FrameworkElement Note(string text, Color? color = null) => D.Caption(text, 14, color ?? D.Ink1);

    private static FrameworkElement CpuCard(CpuTest t, CpuResult cpu)
    {
        var run = cpu.Runs.FirstOrDefault(r => r.Test == t);
        return Card($"Processor test {t.Number()}{(t.MultiCore() ? " · all cores" : "")}", t.Title(), cpu.Points(t), D.Cpu,
            Note(run == null ? "not run" : RunWords.Kernels("  ·  ", run.Rates.Select(r => $"{RunWords.Kernel(r.name)} {(r.rate < 100 ? r.rate.F(1) : r.rate.N0())}")) + "  ops/s", D.Ink1));
    }

    private static IEnumerable<FrameworkElement> MemCards(MemResult m)
    {
        yield return Card("Memory test 1", "RAM", m.RamPoints, D.Mem, Metrics(
            Metric("Read GB/s", m.Ram.Read.F(1)), Metric("Write GB/s", m.Ram.Write.F(1)), Metric("Copy GB/s", m.Ram.Copy.F(1)),
            Metric("Latency ns", m.Ram.LatencyNs.F(0))),
            Note("Every core streaming a buffer far bigger than the caches; latency is one random access."));
        yield return Card("Memory test 2", "Storage", m.StoragePoints, D.Mem,
            Metrics(Metric("Sequential read MB/s", m.Storage.SeqRead.N0()), Metric("Sequential write MB/s", m.Storage.SeqWrite.N0())),
            Metrics(Metric("Random read IOPS", m.Storage.RandomRead.N0()), Metric("Random write IOPS", m.Storage.RandomWrite.N0())),
            Note($"{m.Storage.FileMb} MB test file, deleted afterwards. 4 MB sequential blocks; random 4 KB blocks from 4 threads. " +
                 (m.Storage.Direct ? "Unbuffered I/O: every transfer reached the drive." : "Windows cached the reads.")));
        yield return Card("Memory test 3", "Database", m.DbPoints, D.Mem, Metrics(
            Metric("Messages saved/s", m.Db.Insert.N0()), Metric("Marked read/s", m.Db.Update.N0()), Metric("Chats opened/s", m.Db.Query.N0())),
            Note("SQLite like a messaging app, with Windows' own SQLite (WAL, synchronous NORMAL): 20,000 messages, each save its own transaction, each chat its latest 30 messages."));
    }

    private static FrameworkElement UxCard(UxTest t, int points, params UIElement[] content) =>
        Card($"Everyday test {t.Number()}", t.Title(), points, D.Ux, content);

    /// <summary>One clip or export: its rate, what it is, how it ran — a column of equal width, so four never run together.</summary>
    private static FrameworkElement CodecMetric(string value, string name, string how, bool ok)
    {
        var c = Ui.VStack(1, D.Mono(value, 17, ok ? D.Ink0 : D.EmberText, Forge.W.Bold), D.Caption(name, 13), D.Caption(how, 13, ok ? D.Ink1 : D.EmberText)).Pad(0, 0, 8, 0);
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
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(56) });
        foreach (var _ in VideoGrid.Tiers) g.ColumnDefinitions.Add(new ColumnDefinition());
        for (int r = 0; r <= rows.Count; r++) g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        for (int i = 0; i < VideoGrid.Tiers.Length; i++)
        {
            var t = D.Mono(VideoGrid.Tiers[i].Label, 13, D.Ink1, Forge.W.Regular, TextAlignment.Center);
            Grid.SetColumn(t, i + 1);
            g.Children.Add(t);
        }
        for (int r = 0; r < rows.Count; r++)
        {
            var name = D.Mono(rows[r].name, 13, D.Ink1, Forge.W.Bold).Pad(0, 3, 0, 3);
            Grid.SetRow(name, r + 1);
            g.Children.Add(name);
            for (int i = 0; i < rows[r].cells.Length; i++)
            {
                var c = rows[r].cells[i];
                FrameworkElement t = c switch
                {
                    VideoGrid.Cell.Yes => Icons.Of(Icons.Check, accent, 15, 2.6),
                    VideoGrid.Cell.Unsupported => Icons.Of(Icons.Close, D.EmberText, 14, 2.4),
                    _ => Ui.Text(c.Mark(), 14, D.Ink2, Forge.W.Bold),
                };
                t.Align(HorizontalAlignment.Center, VerticalAlignment.Center);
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
            ? Metrics(Metric("Layout", w.Layout.F(0)), Metric("Canvas", w.Canvas.F(0)), Metric("CSS", w.Css.F(0)), Metric("SVG", w.Svg.F(0)), Metric("JS ops/s", w.Js.F(0), D.Ink1))
            : Note("The browser test didn't finish on this PC.", D.Ink1));
        yield return UxCard(UxTest.Scroll, ux.ScrollPoints, ux.Scroll is { } sc
            ? Metrics(Metric("Speed held px/s", sc.Speed.N0()), Metric("Dropped frames", $"{sc.DroppedPct:0.0}%", D.Ink1))
            : Note("The scrolling test didn't finish on this PC.", D.Ink1));
        yield return UxCard(UxTest.Gallery, ux.GalleryPoints, ux.Gallery is { } ga
            ? Metrics(Metric("JPEG MP/s", ga.Jpeg.F(1)), Metric("WebP MP/s", ga.Webp.F(1)), Metric("AVIF MP/s", ga.Avif > 0 ? ga.Avif.F(1) : "—", ga.Avif > 0 ? D.Ink0 : missing))
            : Note("The gallery test didn't finish on this PC.", D.Ink1));
        yield return UxCard(UxTest.Photo, ux.PhotoPoints, Metric("Megapixels edited per second", ux.PhotoMps.F(1)),
            Note("Fisheye lens, blur, portrait bokeh, sharpening and a colour grade on a 12 MP photo, on the GPU."));
        var video = new List<UIElement>();
        if (ux.Video is { } v)
        {
            foreach (bool k8 in new[] { false, true })
                video.Add(CodecRow(v.Codecs.Where(c => c.Clip.K8() == k8).Select(c =>
                    CodecMetric(c.Fps > 0 ? c.Fps.F(0) : "—", $"{c.Clip.Res()} {c.Clip.Codec().Short()}", c.Fps > 0 ? (c.Hardware ? "hardware" : "software") : "n/a", c.Fps > 0)), pad: 4));
            video.Add(GridTable(Enum.GetValues<VideoCodec>().Select(c => (c.Short(), VideoGrid.Playback(v, c))).ToList(), D.Ux));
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
            export.Add(GridTable(new[] { VideoCodec.Avc, VideoCodec.Hevc, VideoCodec.Av1 }.Select(c => (c.Short(), VideoGrid.Export(e, c))).ToList(), D.Ux));
            foreach (var j in e.Jobs.Where(j => j.Error != null)) export.Add(Note($"{j.Job.Res()} {j.Job.Label()}: {j.Error}", missing));
        }
        export.Add(Note($"Frames per second exporting a graded edit; each export is decoded again and compared with what went in — below {(int)UxScore.MinPsnr} dB it doesn't count."));
        yield return UxCard(UxTest.Export, ux.ExportPoints, export.ToArray());
        yield return UxCard(UxTest.Qr, ux.QrPoints, ux.Qr is { } q
            ? [Metrics(Metric("Scans/s (zxing-cpp)", q.Rate.F(1)), Metric("Missed", q.Missed.ToString(), q.Missed > 0 ? missing : D.Ink1)),
               Note("zxing-cpp scans 32 camera-like frames on one thread; Windows has no scanner of its own to compare with.")]
            : [Note("The QR test didn't finish on this PC.", D.Ink1)]);
        if (ux.Error != null) yield return Note($"UX: {ux.Error}", missing);
    }

    private static IEnumerable<FrameworkElement> AiCards(AiResult ai)
    {
        var missing = D.EmberText;
        // the phones run INT8 everywhere; here the CPU runs the INT8 models and the GPU (DirectML) their float16 conversion — each row says which
        yield return Card("AI · 6 models · INT8 / FP16", "CPU · GPU", ai.Score, D.Ai,
            Metrics(AiTests.Scored.Select(a => { int pts = ai.AccelScore(a); return Metric($"{a.Label()} {a.Precision()} points", pts > 0 ? pts.N0() : "—", pts > 0 ? D.Ink0 : missing); }).ToArray()),
            Note("The CPU runs the 8-bit (INT8) models; the GPU runs the same models as float16 through DirectML, with the weights dequantized — as the phones' GPU delegates do."),
            Note("The CPU and the GPU count half each. The NPU isn't scored: no NPU runtime reaches every device."));
        foreach (var t in AiTests.All)
        {
            var col = Ui.VStack(10,
                Ui.VStack(6, D.Row(8, D.Dot(D.Ai), D.Eyebrow($"AI test {t.Number()}", D.Ink1)), D.Title(RunWords.Nice(t.Title())), D.Caption(t.Model(), 13)),
                Metrics(AiTests.Scored.Select(a =>
                {
                    double ips = ai.Ips(t, a);
                    return Metric($"{a.Label()} {a.Precision()} inferences/s", ips > 0 ? (ips < 100 ? ips.F(1) : ips.N0()) : "—", ips > 0 ? D.Ink0 : missing);
                }).ToArray()));
            // why an accelerator has no number here. A PC without an NPU says so once, on the summary above; any other
            // reason — a wrong answer, a failure, a crash before — belongs to its model
            foreach (var run in ai.Runs.Where(r => r.Test == t && r.Error != null && !(r.Accel == AiAccel.Npu && r.Error == ai.NpuProblem)))
                col.Children.Add(Note($"{run.Accel.Label()}: {run.Error}", missing));
            yield return D.Card(col);
        }
    }

    private static FrameworkElement GpuCard(GpuTestResult g, BenchmarkResult result) => Card($"Graphics test {g.Test.Number()}", g.Test.Title(), g.Points, D.Gpu,
        g.Supported
            ? Metrics(Metric("Average fps", g.AvgFps.F(1)), Metric("1% low fps", g.LowFps.F(1)), Metric("Stability", $"{g.StabilityPct:0}%"), Metric("Frames", g.Frames.ToString()))
            : Note($"Not run: {result.RayTracingProblem ?? "the GPU has no ray tracing"} — 0 points."));
}
