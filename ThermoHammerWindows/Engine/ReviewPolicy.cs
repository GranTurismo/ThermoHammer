using System.Globalization;
using System.Text.RegularExpressions;

namespace ThermoHammer.Engine;

/// <summary>
/// When to ask for a Microsoft Store rating. The app asks as the result of a run that just finished is closed, and only
/// after a run worth being pleased with: verified, with every part scored, and good news on screen (<see cref="Pleased"/>: a
/// run that stands well against its model or the board, or won a duel). Windows shows its rating dialog every time
/// it is asked, so the limits are the app's own: a gap between asks, a cap on them, and never again once the user rated.
/// The same rule as Android's ReviewPolicy.kt and iOS's ReviewPrompt.swift (which cannot know whether the user rated).
/// </summary>
public static class ReviewPolicy
{
    public static readonly TimeSpan MinGap = TimeSpan.FromDays(120);
    public const int MaxAsks = 3;

    /// <summary>The share of its group a run has to beat for the server's "Faster than N%" line to count as good news.</summary>
    public const int PleasedPercent = 50;

    /// <summary><paramref name="lastAskedAt"/> is null when the app never asked. A clock set back (now earlier than the last ask) counts as too soon.
    /// <paramref name="pleased"/>: the outcome on screen is a happy moment (<see cref="Pleased"/>).</summary>
    public static bool ShouldAsk(DateTimeOffset now, DateTimeOffset? lastAskedAt, int asks, bool rated, bool verified, bool complete, bool pleased) =>
        pleased && verified && complete && !rated && asks < MaxAsks && (lastAskedAt is not { } last || now - last >= MinGap);

    /// <summary>
    /// Whether the result on screen is good news: a duel won, "Faster than 50%" or more of its group (the server's line,
    /// <see cref="FasterThanPercent"/>), or among the fastest / normal for its model. Without a verdict, a line or a duel
    /// (offline, a stress test) nothing says so, and the app doesn't ask.
    /// </summary>
    public static bool Pleased(VerdictState verdict, int? fasterThanPercent, bool? duelWon) =>
        duelWon == true || fasterThanPercent >= PleasedPercent || verdict is VerdictState.Fastest or VerdictState.Normal;

    /// <summary>
    /// The N of the server's "Faster than N% of PCs tested" line for the run as a whole (the highest, when several groups say it);
    /// null when none does. A section's or a single test's line ("… in graphics") says little about the run, so it doesn't count.
    /// </summary>
    public static int? FasterThanPercent(IEnumerable<Highlight>? highlights)
    {
        int? best = null;
        foreach (var h in highlights ?? [])
        {
            if (string.Equals(h.Kind, "section", StringComparison.OrdinalIgnoreCase)) continue;
            var m = FasterThan.Match(h.Text ?? "");
            if (!m.Success) continue;
            int n = int.Parse(m.Groups[1].Value, CultureInfo.InvariantCulture);
            if (n <= 100 && (best == null || n > best)) best = n;
        }
        return best;
    }

    private static readonly Regex FasterThan = new(@"^\s*Faster than (\d{1,3})% of ", RegexOptions.CultureInvariant | RegexOptions.IgnoreCase);
}
