using System.Globalization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// PC CHECK (BuyCheck.dc.html) — the health certificate for selling or buying a
// used PC: what it's sold as, a verdict against the verified runs of its model
// (the result's rules: typical, below typical, or not enough runs yet), the
// checks the run measured, and the proof — the run's page on the website as a QR
// code the buyer scans from the machine itself. A run that isn't on the board
// yet is submitted first. It says "below typical", never "fake".
// ─────────────────────────────────────────────────────────────────────────────

public sealed class CertificateView : Grid
{
    private readonly ContentControl body = new();
    private readonly BenchmarkRecord record;
    private readonly ModelStats? stats;
    private readonly Dictionary<string, int>? parts;
    private readonly Func<Task<bool>>? submit;
    private readonly bool statsCountRun;
    private readonly Action close;
    private bool submitting;
    private string? error;

    /// <summary>
    /// Opens the PC check for [record], a verified complete run of this PC. [stats]: its model's statistics (null offline); [parts]: the
    /// run's test scores when it was just measured (the storage check); [submit]: the result screen's own submit (null: submit here).
    /// [statsCountRun]: the statistics already include this run.
    /// </summary>
    public static void Open(BenchmarkRecord record, ModelStats? stats, Dictionary<string, int>? parts, Func<Task<bool>>? submit, bool statsCountRun)
    {
        Action close = () => { };
        close = Sheets.ShowScreen(new CertificateView(record, stats, parts, submit, statsCountRun, () => close()));
    }

    /// <summary>Home's "PC check": this PC's newest verified, complete run — or, without one, how to get one.</summary>
    public static void OpenLatest(Action onRunBenchmark)
    {
        var mine = MyRuns.Build(BenchmarkHistoryStore.Shared.Records, DeviceInfo.Model);
        var rec = mine.Rows.Select(r => r.Record).FirstOrDefault(r => r.ValidityFlags == 0 && r.Complete);
        if (rec == null)
        {
            D.Message($"{ShareLinks.Device} check", $"The check is built from a complete speed test of this {ShareLinks.Device}, made in normal conditions: run the speed test " +
                "first, plugged in, with nothing else open. It takes a few minutes.", "Start the speed test", onRunBenchmark, "Not now");
            return;
        }
        Open(rec, ModelStatsCache.Current, null, null, RunWords.Counted(rec));
        _ = ModelStatsCache.Get();
    }

    private CertificateView(BenchmarkRecord record, ModelStats? stats, Dictionary<string, int>? parts, Func<Task<bool>>? submit, bool statsCountRun,
        Action close)
    {
        this.record = record; this.stats = stats; this.parts = parts; this.submit = submit; this.statsCountRun = statsCountRun; this.close = close;
        Children.Add(Ui.Scroll(body));
        Build();
    }

    private void Build()
    {
        string model = PcHealth.Name(stats);
        var v = RunWords.VerdictFor(record, stats, statsCountRun);
        var col = Ui.VStack(18, D.Header(close, $"{ShareLinks.Device} check"));
        col.Children.Add(Ui.VStack(6, D.Eyebrow("Sold as"), D.H1(model, 28),
            D.Mono(string.Join(" · ", new[] { DeviceInfo.ShortCpu(DeviceInfo.CpuName), DeviceInfo.OsLabel(DeviceInfo.OsPlatform, record.OsVersion ?? DeviceInfo.OsVersion),
                DeviceInfo.TotalRamGb > 0 ? $"{DeviceInfo.TotalRamGb} GB RAM" : null }.Where(s => !string.IsNullOrWhiteSpace(s))), 13, D.Ink1),
            D.Caption($"Checked {record.Timestamp.ToString("d MMM yyyy, HH:mm", CultureInfo.InvariantCulture)}", 13, D.Ink2)));
        // the verdict, by the result's rules
        string line = ResultVerdict.CheckLine(v.State, model) ?? $"Connect to the internet to compare with other {model}s";
        var accent = v.State == VerdictState.Below ? D.Amber : v.State is VerdictState.Fastest or VerdictState.Normal ? D.Teal : D.Hair2;
        var verdict = Ui.VStack(6, D.Title(line, 19, v.State == VerdictState.Below ? D.Amber : D.Ink0));
        if (v.State != VerdictState.None)
            verdict.Children.Add(D.Caption(v.Others == 0 ? $"{v.Pill}." :
                $"Compared with {v.Others.N0()} verified run{(v.Others == 1 ? "" : "s")} of this model.", 13));
        if (RunWords.Range(record.Score, v, stats) is { } range) verdict.Children.Add(range.Pad(0, 8, 0, 0));
        col.Children.Add(D.Card(verdict, 20, accent));
        col.Children.Add(Checks(model));
        col.Children.Add(Proof());
        col.Children.Add(D.Caption("A below-typical result can also mean wear or heat, so this report says \"below typical\", never \"fake\".", 12, D.Ink2));
        var actions = Ui.HStack(12, D.Secondary("Done", close).Grow());
        if (record.ServerId is { } id)
        {
            string url = ShareLinks.Cert(id);
            actions.Children.Add(D.Primary("Share report", () => ShareSheet.Link(ShareLinks.CertText(model, url), url)).Grow());
        }
        col.Children.Add(actions);
        body.Content = D.Column(col, 640, padTop: 20);
    }

    /// <summary>What the run measured: the total and each section against the model's median, and storage when the run was just measured.</summary>
    private FrameworkElement Checks(string model)
    {
        var rows = new List<UIElement>();
        var s = record.Sections();
        int? median = stats?.Total?.Median is int m && m > 0 ? m : null;
        rows.Add(Row("Overall score", $"{record.Score.N0()} points", median is { } md ? $"{Math.Round(record.Score * 100.0 / md):0}% of a typical {model}" : null, true));
        foreach (var key in SectionScores.Keys)
        {
            if (s[key] <= 0) continue;
            int? diff = ResultVerdict.SectionDiff(s[key], ModelStatsCache.SectionMedian(stats, key));
            bool ok = diff is not < -15;
            rows.Add(Row(D.SectionName(key), diff is { } d ? $"{ResultVerdict.DiffText(d)} vs typical" : $"{s[key].N0()} points",
                diff is < -15 ? "below typical" : null, ok, D.Section(key)));
        }
        if (parts != null && parts.TryGetValue("mem.storage", out int st) && stats?.Parts?.TryGetValue("mem.storage", out int sm) == true && sm > 0)
        {
            int d = (int)Math.Round((st / (double)sm - 1) * 100);
            rows.Add(Row("Storage speed", $"{ResultVerdict.DiffText(d)} vs typical", d < -15 ? "drives slow down as they fill" : null, d >= -15));
        }
        var col = Ui.VStack(14, D.Eyebrow("What was checked"), D.Rows(rows));
        return D.Card(col);
    }

    private static FrameworkElement Row(string name, string value, string? note, bool ok, Color? dot = null)
    {
        var mark = Ui.Box(Ui.Text(ok ? "✓" : "!", 13, ok ? D.Teal : D.Amber, Forge.W.Bold).Align(HorizontalAlignment.Center, VerticalAlignment.Center),
            (ok ? D.Teal : D.Amber).WithAlpha(0.14), 999).Size(26, 26);
        var words = Ui.VStack(2, D.Row(8, dot is { } c ? D.Dot(c) : null, D.Title(name)));
        if (note != null) words.Children.Add(D.Caption(note, 12, ok ? D.Ink2 : D.Amber));
        return D.Row(12, mark, words.Grow(), D.Mono(value, 14, ok ? D.Ink0 : D.Amber, Forge.W.Bold, TextAlignment.Right));
    }

    /// <summary>The proof: the run's page on the website as a QR code and a link — or, not on the board yet, the submit.</summary>
    private FrameworkElement Proof()
    {
        if (record.ServerId is { } id)
        {
            string url = ShareLinks.Cert(id);
            var words = Ui.VStack(6, D.Title($"Verified run #{id}"), D.Mono(ShareLinks.Display(url), 13, D.Teal, Forge.W.Bold),
                D.Caption("The buyer scans it to see the server's copy. The report can't be edited.", 13));
            var row = Ui.HStack(20);
            if (QrCode(url) is { } qr) row.Children.Add(qr);
            row.Children.Add(words.Grow());
            row.Stretch = false;
            words.VerticalAlignment = VerticalAlignment.Center;
            var col = Ui.VStack(10, row);
            if (row.Children.Count == 1)
                col.Children.Add(D.Caption("The QR code couldn't be drawn here — the link opens the same page.", 12, D.Amber));
            return D.Card(col);
        }
        var c = Ui.VStack(12, D.Title("Proof needs the run on the rankings"),
            D.Caption($"The report is a page on {ShareLinks.Display(ShareLinks.Home)} built from the run the server verified, so the run has to be in the rankings first.", 13));
        if (record.Submitted)
            c.Children.Add(D.Caption("This run went to the rankings before the app kept its page, so it has no report. Your next verified run will.", 13, D.Ink2));
        else if (!NetworkMonitor.Shared.IsConnected)
            c.Children.Add(D.Caption("Turn on Wi-Fi or Ethernet to add this run to the rankings.", 13, D.Amber));
        else
        {
            if (error != null) c.Children.Add(D.Caption(error, 13, D.EmberText));
            c.Children.Add(D.Small(submitting ? "Adding…" : "Add to rankings", () => _ = Submit(), D.Teal, enabled: !submitting).Align(HorizontalAlignment.Left));
        }
        return D.Card(c);
    }

    private async Task Submit()
    {
        submitting = true; error = null; Build();
        bool ok;
        if (submit != null) ok = await submit();
        else
        {
            try
            {
                var r = await BenchmarkUpload.Submit(record);
                BenchmarkHistoryStore.Shared.MarkSubmitted(record.Id, r.Id);
                ok = true;
            }
            catch (Exception e) { error = e.Message; ok = false; }
        }
        submitting = false;
        if (!ok) error ??= "The run didn't reach the rankings — check the message on the result, then try again.";
        Build();
    }

    private static FrameworkElement? QrCode(string url)
    {
        try
        {
            if (BenchCore.QrEncode(url) is not { } code) return null;
            return new QrCodeView(code.side, code.modules) { Width = 168, Height = 168 }.Align(HorizontalAlignment.Left, VerticalAlignment.Top);
        }
        catch (Exception) { return null; }   // benchcore.dll missing or too old
    }
}

/// <summary>
/// A QR code that stays sharp at any size and display scaling: dark modules on white with the 4-module quiet zone, each module a
/// whole number of screen pixels, drawn without anti-aliasing.
/// </summary>
public sealed class QrCodeView : FrameworkElement
{
    private const int Quiet = 4;
    private readonly int side;
    private readonly byte[] modules;

    public QrCodeView(int side, byte[] modules)
    {
        this.side = side;
        this.modules = modules;
        SnapsToDevicePixels = true;
        UseLayoutRounding = true;
        RenderOptions.SetEdgeMode(this, EdgeMode.Aliased);
    }

    protected override void OnRender(DrawingContext dc)
    {
        double scale = VisualTreeHelper.GetDpi(this).DpiScaleX;
        int n = side + 2 * Quiet;
        int px = Math.Max(1, (int)Math.Floor(Math.Min(ActualWidth, ActualHeight) * scale / n));   // screen pixels per module
        double unit = px / scale, size = unit * n;
        double ox = Math.Round((ActualWidth - size) / 2 * scale) / scale, oy = Math.Round((ActualHeight - size) / 2 * scale) / scale;
        dc.DrawRectangle(Brushes.White, null, new Rect(ox, oy, size, size));
        for (int y = 0; y < side; y++)
            for (int x = 0; x < side;)
            {
                if (modules[y * side + x] == 0) { x++; continue; }
                int run = 1;
                while (x + run < side && modules[y * side + x + run] != 0) run++;   // a row's dark modules in one rectangle
                dc.DrawRectangle(Brushes.Black, null, new Rect(ox + (Quiet + x) * unit, oy + (Quiet + y) * unit, run * unit, unit));
                x += run;
            }
    }
}
