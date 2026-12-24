using System.Windows;
using System.Windows.Controls;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// What the result, Home's last-check card, My PC and the PC check share: this
// model's statistics (GET /benchmark/model, kept a few minutes), the verdict
// built from them, the run's recorded conditions as chips, and test names in
// sentence case.
// ─────────────────────────────────────────────────────────────────────────────

/// <summary>This PC model's statistics on the board, fetched when asked and kept for 5 minutes (a submit asks again).</summary>
public static class ModelStatsCache
{
    private static ModelStats? stats;
    private static DateTime fetchedAt;
    private static Task<ModelStats?>? loading;

    private const string RememberedKey = "boardName";
    /// <summary>The board's name for this PC the last time the app saw it (Home's title offline); null before the first answer.</summary>
    public static string? Remembered => Settings.String(RememberedKey);

    /// <summary>The last answer (null: never fetched, offline, or the request failed).</summary>
    public static ModelStats? Current => stats;
    public static bool Fetched => fetchedAt != default;

    /// <summary>The statistics, from the cache unless [fresh] or older than 5 minutes; null offline or when the request fails.</summary>
    public static Task<ModelStats?> Get(bool fresh = false)
    {
        if (!fresh && fetchedAt != default && DateTime.UtcNow - fetchedAt < TimeSpan.FromMinutes(5)) return Task.FromResult(stats);
        if (loading is { IsCompleted: false } busy && !fresh) return busy;
        if (!NetworkMonitor.Shared.IsConnected) return Task.FromResult(stats);
        return loading = Fetch();
    }

    private static async Task<ModelStats?> Fetch()
    {
        try
        {
            stats = await BenchmarkUpload.FetchModelStats(DeviceInfo.Model);
            fetchedAt = DateTime.UtcNow;
            if (!string.IsNullOrWhiteSpace(stats?.DeviceModel) && stats.DeviceModel != Remembered) Settings.Set(RememberedKey, stats.DeviceModel);
        }
        catch (Exception) { /* offline or the server is down: keep what we had */ }
        return stats;
    }

    /// <summary>What the verdict needs; a model the server knows with no runs yet has no quartiles (its first run is "first").</summary>
    public static VerdictStats? ForVerdict(ModelStats? s) => s == null ? null
        : s.Total is { } t ? new VerdictStats(s.Runs, t.Median, t.P25, t.P75, t.Best) : new VerdictStats(s.Runs, 0, 0, 0, 0);

    /// <summary>The model's median for a section (cpu, mem, gpu, ux, ai), if the server sent one.</summary>
    public static int? SectionMedian(ModelStats? s, string key) =>
        s?.Sections?.FirstOrDefault(kv => string.Equals(kv.Key, key, StringComparison.OrdinalIgnoreCase)) is { Key: not null } kv && kv.Value > 0 ? kv.Value : null;
}

/// <summary>Words for a run's conditions and the tests' names.</summary>
public static class RunWords
{
    /// <summary>
    /// The conditions the run recorded, as chips — amber where they hurt the score: power saving, a warm start, the charger changed, a
    /// busy or covered window, not every section; then verified or not, Windows' version and the scoring version.
    /// </summary>
    public static List<UIElement> Chips(int flags, bool complete, string? osVersion)
    {
        var o = new List<UIElement>();
        if ((flags & BenchFlag.EnvCapped) != 0) o.Add(D.Chip("Power saving on", D.Amber));
        if ((flags & (BenchFlag.WarmStarted | BenchFlag.CooldownTimeout)) != 0) o.Add(D.Chip("Started warm", D.EmberText));
        if ((flags & BenchFlag.PowerEvent) != 0) o.Add(D.Chip("Charger plugged or unplugged", D.Amber));
        if ((flags & BenchFlag.Interference) != 0) o.Add(D.Chip("Busy or covered window", D.Amber));
        if (!complete) o.Add(D.Chip("Not every section ran", D.Amber));
        o.Add(flags == 0 && complete ? D.Chip("Verified") : D.Chip("Unverified", D.Amber));
        if (osVersion is { Length: > 0 } os) o.Add(D.Chip(DeviceInfo.OsLabel(DeviceInfo.OsPlatform, os)));
        o.Add(D.Chip($"Scoring v{BenchmarkScore.Version}"));
        return o;
    }

    private static readonly HashSet<string> Acronyms =
        ["RT", "RAM", "AI", "CPU", "GPU", "UX", "QR", "MEM", "JS", "CSS", "SVG", "4K", "8K", "AV1", "HEVC", "H.264", "VP9", "NPU", "DB", "INT8", "FP16", "HDR", "JSON", "XML", "FFT", "RSA", "SHA", "AES"];

    /// <summary>A CPU kernel's name in plain type: "matrix multiply", with FFT, JSON, AES-256-GCM and the like left as they are.</summary>
    public static string Kernel(string name) =>
        name is "FFT" or "JSON" or "XML" || name.StartsWith("AES") || name.StartsWith("SHA") || name.StartsWith("RSA") ? name : name.ToLowerInvariant();

    /// <summary>Kernel names (and their numbers) in one line that starts with a capital.</summary>
    public static string Kernels(string separator, IEnumerable<string> parts) =>
        string.Join(separator, parts) is { Length: > 0 } s ? char.ToUpperInvariant(s[0]) + s[1..] : "";

    /// <summary>"NEON CITY RT" → "Neon City RT": an engine's upper-case name in title case, acronyms kept.</summary>
    public static string Nice(string upper)
    {
        var words = upper.Split(' ');
        for (int i = 0; i < words.Length; i++)
        {
            string w = words[i];
            if (w.Length == 0 || Acronyms.Contains(w.ToUpperInvariant()) || w.Any(char.IsDigit)) continue;
            words[i] = char.ToUpperInvariant(w[0]) + w[1..].ToLowerInvariant();
        }
        return string.Join(' ', words);
    }

    /// <summary>The verdict for one of this PC's runs against its model's statistics.</summary>
    public static Verdict VerdictFor(BenchmarkRecord rec, ModelStats? stats, bool statsCountRun, string? firstHighlight = null) =>
        ResultVerdict.Of(rec.Score, ModelStatsCache.ForVerdict(stats), statsCountRun, PcHealth.Name(stats), firstHighlight);

    /// <summary>The statistics count a run once it reached the board as a verified, complete run.</summary>
    public static bool Counted(BenchmarkRecord rec) => rec.Submitted && rec.ValidityFlags == 0 && rec.Complete;

    /// <summary>The typical-range bar with its caption ("{others} verified runs" · "typical {p25}–{p75}" or "median {median}"), or null.</summary>
    public static FrameworkElement? Range(int total, Verdict v, ModelStats? stats)
    {
        if (!v.ShowsMedian || ModelStatsCache.ForVerdict(stats) is not { } s) return null;
        var caption = Ui.HStack(8, D.Mono($"{v.Others.N0()} verified run{(v.Others == 1 ? "" : "s")}", 14, D.Ink1, Forge.W.Regular).Grow(),
            D.Mono(v.ShowsBand ? $"typical {s.P25.N0()}–{s.P75.N0()}" : $"median {s.Median.N0()}", 14, D.Ink1, Forge.W.Regular, TextAlignment.Right));
        return Ui.VStack(4, new RangeBar(total, s, v.ShowsBand), caption);
    }
}

/// <summary>
/// What became of a run, as one row of the result's card: in the rankings (press it to change that on My PC), on its way, waiting for a
/// connection, or not added, with the button that sends this one run. The words are <see cref="ResultStatus"/>'s. Shared by the speed
/// test's result and the heat test's.
/// </summary>
internal static class RankStatusRow
{
    public static FrameworkElement View(RankStatus s, string text, Action change, Action send, bool canSend = true, string? error = null)
    {
        // "Not in the rankings: only verified runs go there" → the title and its reason under it
        var (title, note) = Split(text);
        var (icon, tint) = s.State switch
        {
            RankState.Sent => (Icons.Check, D.Teal),
            RankState.Failed or RankState.NotRanked => (Icons.Alert, D.Amber),
            RankState.WaitingOnline => (Icons.Cloud, D.Ink1),
            _ => (Icons.Rankings, D.Ink1),
        };
        if (s.Action == "Change") return D.ListRow(icon, tint, title, note ?? "Click to change", change);
        if (s.State == RankState.Sending)
            return D.FactLine(null, tint, title, note, lead: new Grid { Width = 40, Height = 40 }.Also(g => g.Children.Add(new Spinner(D.Mint, 28))));
        Button? action = s.Action is "Try again" or "Add it" ? D.Small(s.Action, send, enabled: canSend) : null;
        if (error != null) note = error;
        else if (s.State == RankState.NotSent && s.Action != null) note = $"Adds this {ShareLinks.Device}'s model and its scores. No name or account.";
        return D.FactLine(icon, tint, title, note, action);
    }

    private static (string title, string? note) Split(string s)
    {
        int i = s.IndexOf(": ", StringComparison.Ordinal), j = s.IndexOf(". ", StringComparison.Ordinal);
        int at = i > 0 ? i : j;
        return at <= 0 ? (s, null) : (s[..at], char.ToUpperInvariant(s[at + 2]) + s[(at + 3)..]);
    }
}
