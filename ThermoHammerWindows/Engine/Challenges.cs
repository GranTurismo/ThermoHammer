using System.Globalization;

namespace ThermoHammer.Engine;

// ─────────────────────────────────────────────────────────────────────────────
// HIGHLIGHTS AND CHALLENGES — what the server says about a run (its highlights),
// a shared run link as a challenge (thermohammer://challenge/{id}), the duel when
// a run answers one, and who took this PC's challenges. Pure logic with no Windows
// calls (the unit tests compile it as it is); the phones follow the same rules
// (Android ChallengeLink.kt, iOS ChallengeLink.swift). ChallengeStore keeps the state.
// ─────────────────────────────────────────────────────────────────────────────

/// <summary>One thing worth telling about a run, worded by the server: [Text] on its own line, [Inline] inside a sentence
/// ("the 3rd fastest Android phone tested"). [Kind] (board, platform, …) is informational. Shown as given, never rebuilt here.</summary>
public sealed record Highlight(string Text, string Inline, string? Kind = null);

/// <summary>A run as a challenge names it: its board id, device, platform (1 iOS, 2 Android, 3 macOS, 4 Windows) and total.</summary>
public sealed record RunRef(int Id, string DeviceModel, int Os, int TotalScore, DateTime? CreatedAt = null);

/// <summary>One section of a duel: this run's score and the opponent's. [Title] as the server labels it (CPU, MEMORY, …).</summary>
public sealed record DuelSection(string Key, string Title, int Mine, int Theirs);

/// <summary>
/// A run that answered a challenge, against the run that set it, from the answering run's side. [Won]: true this run won, false the
/// opponent did, null a tie (within 1 %); [Margin] = this total ÷ the opponent's − 1. [Headline] and [Detail] are the server's words.
/// </summary>
public sealed record ChallengeDuel(RunRef Opponent, bool? Won, double Margin, List<DuelSection>? Sections, string Headline, string Detail);

/// <summary>Someone took one of this PC's challenges: their run ([Answer]), ours ([Challenge]), who won (null a tie), the server's [Text].</summary>
public sealed record ChallengeAnswer(RunRef Answer, RunRef Challenge, bool? ChallengerWon, string Text);

/// <summary>The challenger's run as the challenge card shows it (fetched from GET /benchmark/{id}).</summary>
public sealed record ChallengeOpponent(string DeviceModel, int Os, int TotalScore, SectionScores? Sections = null);

/// <summary>A challenge waiting to be answered by this PC's next benchmark. [ReceivedAt] in UTC; [Opponent] null until it's fetched.</summary>
public sealed record PendingChallenge(int RunId, DateTime ReceivedAt, ChallengeOpponent? Opponent = null)
{
    /// <summary>A challenge stops waiting this long after it arrived.</summary>
    public static readonly TimeSpan Lifetime = TimeSpan.FromDays(14);

    public bool Expired(DateTime nowUtc) => nowUtc - ReceivedAt >= Lifetime;
}

/// <summary>Challenge links: the app's scheme, registered with Windows (msix/AppxManifest.xml.in).</summary>
public static class ChallengeLink
{
    public const string Scheme = "thermohammer";
    private const string Host = "challenge";

    /// <summary>
    /// The run id of a challenge link: "thermohammer://challenge/123", with a trailing slash, or "thermohammer:challenge/123" (how
    /// Windows may pass it). Null for any other host or path, a run id that isn't a positive number, or one too long to be a run id.
    /// A query or fragment after the id is ignored, as the phones' URI parsers do.
    /// </summary>
    public static int? Parse(string? uri)
    {
        if (string.IsNullOrWhiteSpace(uri)) return null;
        string s = uri.Trim();
        if (!s.StartsWith(Scheme + ":", StringComparison.OrdinalIgnoreCase)) return null;
        s = s[(Scheme.Length + 1)..];
        if (s.StartsWith("//", StringComparison.Ordinal)) s = s[2..];
        int cut = s.IndexOfAny(['?', '#']);
        if (cut >= 0) s = s[..cut];
        if (!s.StartsWith(Host + "/", StringComparison.OrdinalIgnoreCase)) return null;
        string id = s[(Host.Length + 1)..];
        if (id.EndsWith('/')) id = id[..^1];
        if (id.Length is 0 or > 10 || !id.All(char.IsAsciiDigit)) return null;
        return int.TryParse(id, NumberStyles.None, CultureInfo.InvariantCulture, out int v) && v > 0 ? v : null;
    }

    /// <summary>The first challenge link among the app's command-line arguments (a protocol activation passes the link as one).</summary>
    public static int? FromArgs(IEnumerable<string> args) => args.Select(Parse).FirstOrDefault(id => id != null);
}

/// <summary>The challenge rules every platform shares: card texts, which answers to show, how often to ask, what is logged.</summary>
public static class Challenges
{
    /// <summary>The home screen asks the server for answers at most this often (besides once when the app starts).</summary>
    public static readonly TimeSpan AnswersEvery = TimeSpan.FromMinutes(10);
    /// <summary>At most this many of the PC's run ids go into one GET /challenge/answers.</summary>
    public const int MaxIds = 200;
    /// <summary>How many shown answer ids are remembered.</summary>
    public const int MaxSeen = 500;

    /// <summary>
    /// The challenge a run submitted now answers (its challengeOf): the waiting one, but only for a run that finished at or after the
    /// challenge arrived — an older run (MY RUNS, the board, the home card's submit of an earlier run) answers nothing and leaves the
    /// challenge waiting. [finishedAt] is the record's time (this PC's local clock, as BenchmarkRecord keeps it; UTC is taken as UTC).
    /// </summary>
    public static int? ChallengeOf(PendingChallenge? pending, DateTime finishedAt)
    {
        if (pending is not { RunId: > 0 } p) return null;
        DateTime run = finishedAt.Kind == DateTimeKind.Utc ? finishedAt : finishedAt.ToUniversalTime();
        DateTime received = p.ReceivedAt.Kind == DateTimeKind.Local ? p.ReceivedAt.ToUniversalTime() : p.ReceivedAt;
        return run >= received ? p.RunId : null;
    }

    /// <summary>A submit's status line where the duel block can't show (MY RUNS, the board, the home card): the duel's headline after it.</summary>
    public static string WithDuel(string note, ChallengeDuel? duel) =>
        duel is { Headline: { } h } && !string.IsNullOrWhiteSpace(h) ? $"{note} · {h}" : note;

    /// <summary>The CHALLENGE card's text: who to beat once the opponent is known, otherwise that a friend asked.</summary>
    public static string CardText(ChallengeOpponent? opponent, string noun = ShareLinks.Device) => opponent is { } o
        ? $"{o.DeviceModel} scored {ShareLinks.Points(o.TotalScore)}. Can your {noun} beat it?"
        : "A friend challenged you. Run the benchmark to answer.";

    /// <summary>The CHALLENGE ANSWERED card's "+N more" (empty when only one answer is new).</summary>
    public static string MoreText(int unseen) => unseen > 1 ? $"+{(unseen - 1).ToString(CultureInfo.InvariantCulture)} more" : "";

    /// <summary>This PC's runs on the board, newest first, at most [MaxIds]: the challenges it set.</summary>
    public static List<int> OwnIds(IEnumerable<BenchmarkRecord> records) => records
        .Where(r => r.ServerId is > 0).OrderByDescending(r => r.Timestamp).Select(r => r.ServerId!.Value).Distinct().Take(MaxIds).ToList();

    /// <summary>The answers not shown yet, in the server's order (newest first).</summary>
    public static List<ChallengeAnswer> Unseen(IEnumerable<ChallengeAnswer> answers, IReadOnlySet<int> seen) =>
        answers.Where(a => a.Answer is { Id: > 0 } && !seen.Contains(a.Answer.Id)).ToList();

    /// <summary>Whether to ask for answers now: always the first time, then at most every [AnswersEvery].</summary>
    public static bool ShouldPoll(DateTime? lastUtc, DateTime nowUtc) => lastUtc is not { } last || nowUtc - last >= AnswersEvery;

    /// <summary>challenge_answered's margin_pct: the margin as a whole percent (−0.214 → −21).</summary>
    public static int MarginPct(double margin) => (int)Math.Round(margin * 100, MidpointRounding.AwayFromZero);

    /// <summary>A who-won flag for analytics: 1 yes, 0 no, −1 a tie.</summary>
    public static int WonFlag(bool? won) => won switch { true => 1, false => 0, null => -1 };

    /// <summary>A duel row's bars: each score as a share of the larger of the two (0 when both are 0).</summary>
    public static (double mine, double theirs) BarShares(int mine, int theirs)
    {
        double top = Math.Max(Math.Max(mine, theirs), 0);
        return top <= 0 ? (0, 0) : (Math.Max(mine, 0) / top, Math.Max(theirs, 0) / top);
    }
}
