using System.Text.Json.Serialization;

namespace ThermoHammer.Api.Models;

/// <summary>A true, flattering line about one run: "Faster than 82% of phones tested".</summary>
public class Highlight
{
    /// <summary>The line on its own: "The fastest Xiaomi phone tested".</summary>
    public required string Text { get; init; }
    /// <summary>The same line inside a sentence: "the fastest Xiaomi phone tested".</summary>
    public required string Inline { get; init; }
    /// <summary>What it compares: board, platform, group, time, model, section, giant, edge, first.</summary>
    public required string Kind { get; init; }
    /// <summary>How good it sounds, for picking the best few (not sent).</summary>
    [JsonIgnore] public double Value { get; init; }
    /// <summary>Share of the group it beats (1 = all of them); a narrower group's line must beat more to be worth showing.</summary>
    [JsonIgnore] public double Beaten { get; init; }
}

/// <summary>
/// The best things that can truthfully be said about a run, found by trying every comparison the board allows and
/// keeping the ones that flatter it most:
///
///   · a crown in any group ("The fastest Xiaomi phone tested") beats a percentage, and a 2nd/3rd place in a big group
///     ("The 2nd fastest phone tested") beats a plain one;
///   · the broader the group the better (devices → phones → Android phones → a brand or a chip → this week → this model);
///   · a slow phone still wins somewhere: a section or a single test ("Faster than 90% of phones tested in storage
///     speed"), a famous device it beats overall ("Faster than the iPhone XS Max") or in one test although that device
///     is faster overall ("Beats the iPhone 14 in 4K video playback"), or being the first of its model on the board.
///
/// Every line is true on today's board: other devices count with their best verified run (what the leaderboard shows),
/// ties never count as beaten, percentages round down, and a group needs enough members for each wording. The lines
/// change as the board grows, so they are computed when asked, never stored.
/// </summary>
public static class Highlights
{
    public const int Max = 3;

    // how a section or a single test is named after "in": "Faster than 90% of phones tested in graphics"
    private static readonly (string Key, string Label, bool Section)[] Areas =
    [
        ("cpu", "CPU speed", true),
        ("mem", "memory and storage", true),
        ("gpu", "graphics", true),
        ("ux", "everyday apps", true),
        ("ai", "AI", true),
        ("cpu.multi", "multi-core CPU speed", false),
        ("mem.ram", "RAM speed", false),
        ("mem.storage", "storage speed", false),
        ("mem.db", "app database speed", false),
        ("gpu.rt", "ray tracing", false),
        ("ux.web", "web browsing", false),
        ("ux.scroll", "scrolling", false),
        ("ux.gallery", "photo gallery speed", false),
        ("ux.photo", "photo editing", false),
        ("ux.video", "4K video playback", false),
        ("ux.export", "video export", false),
        ("ux.qr", "QR scanning", false),
        ("ai.cpu", "AI on the CPU", false),
        ("ai.gpu", "AI on the GPU", false),
    ];

    // chip codes as people know them; anything else is shown as reported. Only ones that are certain.
    private static readonly Dictionary<string, string> ChipNames = new(StringComparer.OrdinalIgnoreCase)
    {
        ["SM8750"] = "Snapdragon 8 Elite",
        ["SM8650"] = "Snapdragon 8 Gen 3",
        ["SM8550"] = "Snapdragon 8 Gen 2",
        ["SM7750"] = "Snapdragon 7 Gen 4",
        ["SM6375"] = "Snapdragon 695",
        ["s5e9965"] = "Exynos 2600",
        ["s5e9945"] = "Exynos 2400",
        ["MT6993"] = "Dimensity 9500",
        ["MT6893"] = "Dimensity 1200",
        ["MT6835"] = "Dimensity 6100+",
        ["MT6833"] = "Dimensity 700",
        ["MT6789"] = "Helio G99",
    };

    private enum Kind { Phone, Tablet, Mac, Pc }

    private static Kind KindOf(BenchmarkRun r) => r.Os switch
    {
        OsPlatform.macOS => Kind.Mac,
        OsPlatform.Windows => Kind.Pc,
        OsPlatform.iOS when r.DeviceModel.StartsWith("iPad", StringComparison.OrdinalIgnoreCase) => Kind.Tablet,
        _ => Kind.Phone,
    };

    private static bool Mobile(BenchmarkRun r) => KindOf(r) is Kind.Phone or Kind.Tablet;

    /// <summary>A chip by its marketing name when known; null when the device didn't report one.</summary>
    public static string? Chip(string? soc)
    {
        var s = soc?.Trim();
        if (string.IsNullOrEmpty(s) || s.Equals("None", StringComparison.OrdinalIgnoreCase) || s.Equals("unknown", StringComparison.OrdinalIgnoreCase))
            return null;
        return ChipNames.TryGetValue(s, out var name) ? name : s;
    }

    /// <summary>"INFINIX" → "Infinix"; brands written in capitals on purpose (HONOR, OPPO) stay.</summary>
    public static string Brand(string manufacturer)
    {
        var m = manufacturer.Trim();
        if (m.Length > 4 && m.ToUpperInvariant() == m && m is not ("HONOR" or "NOTHING"))
            return char.ToUpperInvariant(m[0]) + m[1..].ToLowerInvariant();
        return m.Equals("vivo", StringComparison.OrdinalIgnoreCase) ? "vivo" : m;
    }

    /// <summary>"Redmi Note 13 Pro" → "Redmi Note 13 Pros", "iPhone 15 Pro Max" → "iPhone 15 Pro Maxes".</summary>
    public static string Plural(string model)
    {
        var m = model.Trim();
        if (m.Length == 0) return m;
        if (m.EndsWith(')')) return m + " units";
        if (m.EndsWith("Max", StringComparison.Ordinal) || m.EndsWith('s') || m.EndsWith('x')) return m + "es";
        return m + "s";
    }

    /// <summary>The line as it reads inside a sentence: a capitalized first word drops its capital, "GPU" keeps it.</summary>
    public static string InlineOf(string text)
    {
        int space = text.IndexOf(' ');
        var first = space < 0 ? text : text[..space];
        bool acronym = first.Length > 1 && first.All(c => !char.IsLetter(c) || char.IsUpper(c));
        return acronym || text.Length == 0 ? text : char.ToLowerInvariant(text[0]) + text[1..];
    }

    private static Highlight Make(string text, string kind, double value, double beaten = 0) =>
        new() { Text = text, Inline = InlineOf(text), Kind = kind, Value = value, Beaten = beaten };

    private static double Size(int n) => n / (n + 3.0);

    private static string Ordinal(int n) => n switch { 2 => "2nd", 3 => "3rd", _ => $"{n}th" };

    /// <summary>
    /// The best line for a run against a group ([others]: one score per other member), or null when nothing flattering
    /// is true: a crown with one or more others, 2nd/3rd with four or more, a percentage with ten or more, "most" with
    /// three or more. [one]/[many] name the members ("Xiaomi phone"/"Xiaomi phones"), [tail] ends it ("tested",
    /// "tested this week"), [area] is a section or test ("graphics") or null for the total.
    /// </summary>
    private static Highlight? Rank(double mine, IReadOnlyList<double> others, string one, string many, string tail,
        string? area, double weight, string kind)
    {
        int n = others.Count;
        if (n == 0 || mine <= 0) return null;
        int beaten = others.Count(o => mine > o);
        string end = area is null ? tail : $"{tail} in {area}";
        double q = (double)beaten / n;
        if (beaten == n)
            return Make($"The fastest {one} {end}", kind, weight * (0.4 + 0.6 * Size(n)), q);
        int place = 1 + others.Count(o => o > mine);
        if (place is 2 or 3 && n >= 4)
            return Make($"The {Ordinal(place)} fastest {one} {end}", kind, weight * (place == 2 ? 0.93 : 0.88) * Size(n), q);
        if (n >= 10 && q >= 0.5)
            return Make($"Faster than {(int)Math.Floor(100 * q + 1e-9)}% of {many} {end}", kind, weight * q * Size(n), q);
        if (n >= 3 && q > 0.5)
            return Make($"Faster than most {many} {end}", kind, weight * q * Size(n) * 0.9, q);
        return null;
    }

    /// <summary>How much beating this device impresses: the names everybody knows count more.</summary>
    private static double Fame(BenchmarkRun r)
    {
        if (r.Os is OsPlatform.iOS or OsPlatform.macOS) return 1.0;
        string brand = r.DeviceManufacturer.Trim().ToLowerInvariant(), model = r.DeviceModel;
        if (brand == "google" || model.Contains("Pixel", StringComparison.OrdinalIgnoreCase)) return 0.95;
        if (brand == "samsung")
            return model.Contains("Galaxy S", StringComparison.OrdinalIgnoreCase) || model.Contains("Galaxy Z", StringComparison.OrdinalIgnoreCase)
                ? 0.95 : 0.85;
        return 0.6;
    }

    /// <summary>A run's score in a section or test (the keys of <see cref="Areas"/>).</summary>
    private static int Points(BenchmarkRun r, string key, Dictionary<string, int> parts) => key switch
    {
        "cpu" => r.CpuScore,
        "mem" => r.MemScore,
        "gpu" => r.Score,
        "ux" => r.UxScore,
        "ai" => r.AiScore,
        _ => parts.TryGetValue(key, out var p) ? p : 0,
    };

    /// <summary>
    /// The best lines for [run] (best first, at most [max], one per kind), against [board]: every verified run of the
    /// current scoring version, [run] included or not. [now] places "this week" and "today". Empty for a run that isn't
    /// verified and current — it isn't on the board.
    /// </summary>
    public static List<Highlight> For(BenchmarkRun run, IReadOnlyList<BenchmarkRun> board, DateTime now, int max = Max)
    {
        if (run.ValidityFlags != 0 || run.BenchmarkVersion != BenchmarkScoring.CurrentVersion || run.TotalScore <= 0)
            return [];
        var all = board.Where(r => r.Id != run.Id && r.ValidityFlags == 0 && r.BenchmarkVersion == BenchmarkScoring.CurrentVersion)
            .ToList();
        var sameModel = all.Where(r => SameModel(r, run)).ToList();
        // every other model once, by its best run (ties: the earliest) — what the leaderboard shows
        var others = Best(all.Where(r => !SameModel(r, run)));
        var parts = new Dictionary<int, Dictionary<string, int>>();
        Dictionary<string, int> PartsOf(BenchmarkRun r) =>
            parts.TryGetValue(r.Id, out var p) ? p : parts[r.Id] = BenchmarkScoring.Parts(r);
        var mine = PartsOf(run);

        var kind = KindOf(run);
        bool mobile = Mobile(run);
        var found = new List<Highlight?>();

        // the groups to rank in: (members, one, many, weight, kind, with sections and tests)
        var groups = new List<(List<BenchmarkRun> Members, string One, string Many, double Weight, string Kind, bool Areas)>();
        // "devices" for a phone only when the board has computers too: otherwise "phones" says the same, more naturally
        if (!mobile || others.Any(r => !Mobile(r)))
            groups.Add((others, "device", "devices", 1.0, "board", !mobile));
        if (mobile)
            groups.Add((others.Where(Mobile).ToList(), kind == Kind.Tablet ? "phone or tablet" : "phone",
                kind == Kind.Tablet ? "phones and tablets" : "phones", 0.98, "board", true));
        var (platformOne, platformMany) = kind switch
        {
            Kind.Mac => ("Mac", "Macs"),
            Kind.Pc => ("Windows PC", "Windows PCs"),
            Kind.Tablet => ("iPad", "iPads"),
            _ => run.Os == OsPlatform.iOS ? ("iPhone", "iPhones") : ("Android phone", "Android phones"),
        };
        groups.Add((others.Where(r => r.Os == run.Os && KindOf(r) == kind).ToList(), platformOne, platformMany, 0.96, "platform", true));

        string noun = kind switch { Kind.Pc => "PC", Kind.Mac => "Mac", Kind.Tablet => "tablet", _ => "phone" };
        if (run.Os != OsPlatform.iOS && run.Os != OsPlatform.macOS)
        {
            string brand = Brand(run.DeviceManufacturer);
            if (brand.Length > 0)
                groups.Add((others.Where(r => KindOf(r) == kind && Brand(r.DeviceManufacturer).Equals(brand, StringComparison.OrdinalIgnoreCase)).ToList(),
                    $"{brand} {noun}", $"{brand} {noun}s", 0.82, "group", false));
        }
        if (kind != Kind.Mac && Chip(run.SocModel) is { } chip)
            groups.Add((others.Where(r => Chip(r.SocModel) is { } c && c.Equals(chip, StringComparison.OrdinalIgnoreCase)).ToList(),
                $"{chip} {noun}", $"{chip} {noun}s", 0.78, "group", false));

        // a narrower group (a platform, a brand, a chip, this week) only adds something when it beats more of its group
        // than the broadest line does: "The fastest Android phone tested" says nothing new under "The fastest phone tested"
        double broadest = 0;
        foreach (var g in groups)
        {
            var overall = Rank(run.TotalScore, g.Members.Select(r => (double)r.TotalScore).ToList(), g.One, g.Many, "tested", null, g.Weight, g.Kind);
            if (g.Kind == "board") broadest = Math.Max(broadest, overall?.Beaten ?? 0);
            else if (overall is not null && overall.Beaten <= broadest) overall = null;
            found.Add(overall);
            if (!g.Areas) continue;
            foreach (var (key, label, section) in Areas)
            {
                int p = Points(run, key, mine);
                // ray tracing only among devices that have it; a test this device couldn't run says nothing
                var members = key == "gpu.rt" ? g.Members.Where(r => r.RayTracing).ToList() : g.Members;
                var h = Rank(p, members.Select(r => (double)Points(r, key, PartsOf(r))).ToList(), g.One, g.Many, "tested",
                    label, g.Weight * (section ? 0.85 : 0.72), "section");
                found.Add(h);
            }
        }

        // this week and today: the run itself must be that recent
        string timeOne = mobile ? (kind == Kind.Tablet ? "phone or tablet" : "phone") : "device";
        string timeMany = mobile ? (kind == Kind.Tablet ? "phones and tablets" : "phones") : "devices";
        foreach (var (days, words, weight) in new[] { (7, "this week", 0.74), (1, "today", 0.66) })
        {
            var since = now.AddDays(-days);
            if (run.CreatedAt < since) continue;
            var recent = Best(all.Where(r => !SameModel(r, run) && r.CreatedAt >= since && (!mobile || Mobile(r))));
            var h = Rank(run.TotalScore, recent.Select(r => (double)r.TotalScore).ToList(), timeOne, timeMany,
                $"tested {words}", null, weight, "time");
            found.Add(h is not null && h.Beaten > broadest ? h : null);
        }

        // its own model: the fastest one tested, faster than most, or the first on the board
        string model = run.DeviceModel.Trim();
        if (sameModel.Count > 0)
            found.Add(Rank(run.TotalScore, sameModel.Select(r => (double)r.TotalScore).ToList(), model, Plural(model), "tested", null, 0.7, "model"));
        if (sameModel.All(r => r.CreatedAt > run.CreatedAt || (r.CreatedAt == run.CreatedAt && r.Id > run.Id)))
            found.Add(Make($"The first {model} on the leaderboard", "first", sameModel.Count == 0 ? 0.35 : 0.3));

        // famous devices it beats overall: the closer the race, the better it sounds. Phones against phones and computers
        // against computers: a phone beating a Mac at one test says more about the two platforms than about the phone
        var rivals = others.Where(r => Mobile(r) == mobile).ToList();
        var giant = rivals.Where(r => run.TotalScore > r.TotalScore)
            .Select(r => (Run: r, Value: 0.8 * Fame(r) * Math.Pow((double)r.TotalScore / run.TotalScore, 2)))
            .OrderByDescending(x => x.Value).FirstOrDefault();
        if (giant.Run is not null)
            found.Add(Make($"Faster than the {giant.Run.DeviceModel.Trim()}", "giant", giant.Value));

        // a faster device it still beats in a section or a test (by at least 3%): the bigger that device, the better
        Highlight? edge = null;
        foreach (var r in rivals.Where(r => r.TotalScore > run.TotalScore))
        {
            double size = Math.Min(1, Math.Sqrt((double)r.TotalScore / run.TotalScore) / 1.5);
            foreach (var (key, label, section) in Areas)
            {
                int a = Points(run, key, mine), b = Points(r, key, PartsOf(r));
                if (a <= 0 || b <= 0 || a < b * 1.03) continue;
                double value = 0.62 * Fame(r) * size * (section ? 1.0 : 0.85);
                if (edge is null || value > edge.Value)
                    edge = Make($"Beats the {r.DeviceModel.Trim()} in {label}", "edge", value);
            }
        }
        found.Add(edge);

        // best first, one line per kind
        var picked = new List<Highlight>();
        foreach (var h in found.OfType<Highlight>().OrderByDescending(h => h.Value).ThenBy(h => h.Text, StringComparer.Ordinal))
        {
            if (picked.Count >= max) break;
            if (picked.Any(p => p.Kind == h.Kind)) continue;
            picked.Add(h);
        }
        return picked;
    }

    private static bool SameModel(BenchmarkRun a, BenchmarkRun b) =>
        a.Os == b.Os && string.Equals(a.DeviceModel.Trim(), b.DeviceModel.Trim(), StringComparison.OrdinalIgnoreCase);

    /// <summary>Each model's best run (ties: the earliest).</summary>
    private static List<BenchmarkRun> Best(IEnumerable<BenchmarkRun> runs) => runs
        .GroupBy(r => (r.Os, Model: r.DeviceModel.Trim().ToLowerInvariant()))
        .Select(g => g.OrderByDescending(r => r.TotalScore).ThenBy(r => r.Id).First())
        .ToList();
}
