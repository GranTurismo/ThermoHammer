using System.Globalization;
using System.Text;

namespace ThermoHammer.Engine;

/// <summary>
/// Numbers on screen (redesign polish A3), the one helper every score goes through. The app prints numbers in the invariant
/// culture whatever the PC's region (App.xaml.cs: "1,234" as the phones print them, and what is hashed never picks up a
/// decimal comma), so Windows shows "13,800". Given a culture that groups with a space (fr, ru, ka …) the gap is always a
/// narrow no-break space (U+202F), never a full one: neither JetBrains Mono nor Space Grotesk has that glyph, so Windows draws
/// it from Segoe UI, about a third of a mono digit wide, and a number never breaks across lines. Comma, dot and apostrophe
/// groupings are unchanged. Pure: no WPF.
/// </summary>
public static class Num
{
    /// <summary>The thin gap.</summary>
    public const char Gap = ' ';
    private static readonly char[] spaces = [' ', ' ', ' ', ' ', ' '];

    /// <summary>The culture numbers are grouped in: the app's (invariant).</summary>
    public static CultureInfo Culture => CultureInfo.InvariantCulture;

    /// <summary>"13,800" — or "13 800" (thin), "13.800", "13’800" in a culture that groups that way.</summary>
    public static string Group(long v, CultureInfo? culture = null) => Thin(v.ToString("N0", culture ?? Culture));

    public static string Group(double v, CultureInfo? culture = null) =>
        Thin(Math.Round(v, MidpointRounding.AwayFromZero).ToString("N0", culture ?? Culture));

    /// <summary>"13,800 points".</summary>
    public static string Points(long v, CultureInfo? culture = null) => $"{Group(v, culture)} points";

    /// <summary>
    /// [s] with every space-like group separator inside a number made the thin gap: a space between a digit and exactly three digits
    /// that end the group ("13 800", "1 234 567"). Other spaces ("5 min", "2 of 3") stay as they are.
    /// </summary>
    public static string Thin(string s)
    {
        if (s.IndexOfAny(spaces) < 0) return s;
        var b = new StringBuilder(s);
        for (int i = 1; i + 3 < b.Length; i++)
        {
            if (Array.IndexOf(spaces, b[i]) < 0 || !char.IsDigit(b[i - 1])) continue;
            if (char.IsDigit(b[i + 1]) && char.IsDigit(b[i + 2]) && char.IsDigit(b[i + 3]) && (i + 4 >= b.Length || !char.IsDigit(b[i + 4])))
                b[i] = Gap;
        }
        return b.ToString();
    }
}

/// <summary>
/// Home's big title (redesign polish A2). Before the server has named this PC (first launch offline, or a model it can't name), a
/// raw code is never the title: the maker is ("Lenovo"), and the code leads the line under it ("21HM0034US · Windows 11 · 16 GB").
/// The same rules as the phones' PhoneTitle. Pure: no WPF.
/// </summary>
public static class DeviceTitle
{
    /// <summary>[Title] for the H1; [Code] (when not null) leads the small line.</summary>
    public sealed record Shown(string Title, string? Code);

    /// <summary>
    /// A model that reads like a code: it contains "_", or it is one token of letters, digits and hyphens with 4 or more digits
    /// ("21HM0034US", "2107113SG", "20XW0055GE"), or such a token with a hyphen, a letter and a digit ("SM-S921B", "15-dw1001nia").
    /// </summary>
    public static bool LooksLikeCode(string? model)
    {
        string m = (model ?? "").Trim();
        if (m.Length == 0) return false;
        if (m.Contains('_')) return true;
        if (m.Any(char.IsWhiteSpace) || !m.All(c => char.IsLetterOrDigit(c) || c == '-')) return false;
        int digits = m.Count(char.IsDigit);
        return digits >= 4 || (m.Contains('-') && digits >= 1 && m.Any(char.IsLetter));
    }

    /// <summary>The maker in normal case: "LENOVO" → "Lenovo", "acer" → "Acer"; "HP", "MSI", "ASUS" and "Micro-Star" stay.</summary>
    public static string Maker(string? manufacturer)
    {
        string m = (manufacturer ?? "").Trim();
        if (m.Length == 0) return m;
        if (m == m.ToLowerInvariant()) return char.ToUpperInvariant(m[0]) + m[1..];
        if (m == m.ToUpperInvariant() && m.Length > 4 && !m.Any(char.IsWhiteSpace)) return m[0] + m[1..].ToLowerInvariant();
        return m;
    }

    /// <summary>
    /// [remembered]: the server's name for this PC, if the app has seen it; [manufacturer] and [model]: the PC's own. A remembered name
    /// that is still a code (the server couldn't name it) counts as none.
    /// </summary>
    public static Shown Of(string? remembered, string? manufacturer, string? model)
    {
        string maker = Maker(manufacturer), make = (manufacturer ?? "").Trim(), m = (model ?? "").Trim();
        string reported = Joined(maker, m);
        string bare = make.Length > 0 && m.StartsWith(make, StringComparison.OrdinalIgnoreCase) ? m[make.Length..].Trim() : m;
        if (bare.Length == 0) bare = m;
        bool code = LooksLikeCode(bare);
        string? known = remembered?.Trim() is { Length: > 0 } r
                        && !LooksLikeCode(r)
                        && !(code && (r.Equals(reported, StringComparison.OrdinalIgnoreCase) || r.Equals(bare, StringComparison.OrdinalIgnoreCase)))
            ? Joined(maker, r) : null;
        if (known != null) return new(known, null);
        if (code && maker.Length > 0) return new(maker, bare);
        return new(reported, null);
    }

    /// <summary>DeviceInfo.DisplayName's rule: the maker in front unless the model already starts with it.</summary>
    private static string Joined(string maker, string model) =>
        maker.Length == 0 || model.StartsWith(maker, StringComparison.OrdinalIgnoreCase) ? model : $"{maker} {model}".Trim();
}

/// <summary>
/// The words of the compare screens (redesign polish B1/B2), the same as the phones' CompareWords: who is faster overall, a section's
/// lead in whole percent, and how much of its speed each stress run kept. Only unit-free numbers: a run's raw work units never stand
/// next to another platform's. Pure: no WPF.
/// </summary>
public static class CompareWords
{
    /// <summary>A section's lead: [ALeads] (false: B leads), [Even] (the same score) and the leader over the other in whole percent.</summary>
    public readonly record struct SectionLead(bool ALeads, bool Even, int Percent);

    /// <summary>The same model on both sides: the words say "This run" / "That run" instead of the name twice.</summary>
    public static bool SameModel(string? a, string? b) => string.Equals(a?.Trim(), b?.Trim(), StringComparison.OrdinalIgnoreCase);

    /// <summary>round((higher ÷ lower − 1) × 100).</summary>
    public static int PercentAhead(double a, double b)
    {
        double hi = Math.Max(a, b), lo = Math.Min(a, b);
        return lo <= 0 ? 0 : (int)Math.Round((hi / lo - 1) * 100, MidpointRounding.AwayFromZero);
    }

    /// <summary>"Lenovo ThinkPad X1 is 12% faster overall"; within ±3 %: "About the same overall"; the same model: "This run" / "That run".</summary>
    public static string BenchmarkVerdict(int totalA, int totalB, string nameA, string nameB, bool sameModel)
    {
        if (totalA <= 0 || totalB <= 0) return "About the same overall";
        int n = PercentAhead(totalA, totalB);
        if (n <= 3) return "About the same overall";
        bool aLeads = totalA >= totalB;
        string who = sameModel ? (aLeads ? "This run" : "That run") : (aLeads ? nameA : nameB);
        return $"{who} is {n}% faster overall";
    }

    /// <summary>A section's lead; null when a side is missing (the row shows "—" and no bar).</summary>
    public static SectionLead? Lead(int? a, int? b)
    {
        if (a is not > 0 || b is not > 0) return null;
        if (a == b) return new(true, true, 0);
        int n = PercentAhead(a.Value, b.Value);
        return new(a > b, n == 0, n);
    }

    /// <summary>"+12%" for a lead; "Even" for none.</summary>
    public static string LeadText(SectionLead lead) => lead.Even ? "Even" : $"+{lead.Percent}%";

    /// <summary>"Lenovo Legion 7 keeps 92% of its speed, Galaxy S25 keeps 81%"; the same model on both sides: "This run" / "that run".</summary>
    public static string StressHeadline(string nameA, double keptA, string nameB, double keptB, bool sameModel)
    {
        string a = sameModel ? "This run" : nameA, b = sameModel ? "that run" : nameB;
        return $"{a} keeps {Whole(keptA)}% of its speed, {b} keeps {Whole(keptB)}%";
    }

    /// <summary>A stress run's share line and Present headline: "Keeps 94% of its speed over 5 minutes".</summary>
    public static string KeepsLine(double kept, int minutes) =>
        $"Keeps {Whole(kept)}% of its speed over {minutes} minute{(minutes == 1 ? "" : "s")}";

    private static string Whole(double v) => Math.Round(v, MidpointRounding.AwayFromZero).ToString("0", CultureInfo.InvariantCulture);
}
