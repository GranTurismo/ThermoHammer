using System.Globalization;

namespace ThermoHammer.Api.Models;

/// <summary>A run as a challenge names it: which device, and its score.</summary>
public class RunRef
{
    public int Id { get; set; }
    public required string DeviceModel { get; set; }
    public OsPlatform Os { get; set; }
    public int TotalScore { get; set; }
    public DateTime CreatedAt { get; set; }

    public static RunRef Of(BenchmarkRun r) => new()
    {
        Id = r.Id, DeviceModel = r.DeviceModel.Trim(), Os = r.Os, TotalScore = r.TotalScore,
        CreatedAt = DateTime.SpecifyKind(r.CreatedAt, DateTimeKind.Utc),
    };
}

/// <summary>One section of a duel: both scores.</summary>
public class DuelSection
{
    public required string Key { get; set; }     // cpu, mem, gpu, ux, ai
    public required string Title { get; set; }   // as the apps label it: CPU, MEMORY, GPU, EVERYDAY UX, AI
    public int Mine { get; set; }
    public int Theirs { get; set; }
}

/// <summary>
/// A run that answered a challenge, against the run that set it — told to the person who answered ("you"). The
/// headline always finds the good news first: the win, or the section that won, or the closest one.
/// </summary>
public class DuelDto
{
    public required RunRef Opponent { get; set; }
    /// <summary>True: this run won; false: the challenge's run did; null: within 1 %, a tie.</summary>
    public bool? Won { get; set; }
    /// <summary>This run's total ÷ the opponent's − 1 (0.12 = 12 % ahead).</summary>
    public double Margin { get; set; }
    public List<DuelSection> Sections { get; set; } = new();
    public required string Headline { get; set; }   // "You beat the Galaxy S26 by 12%"
    public required string Detail { get; set; }     // "31,245 to 28,001. Faster in CPU, GPU and AI."
}

/// <summary>Someone took one of your challenges — told to the person who set it.</summary>
public class ChallengeAnswer
{
    public required RunRef Answer { get; set; }
    /// <summary>Your run, the one they answered.</summary>
    public required RunRef Challenge { get; set; }
    /// <summary>True: your run won; false: theirs did; null: a tie.</summary>
    public bool? ChallengerWon { get; set; }
    public required string Text { get; set; }       // "The Pixel 9 took your challenge: 31,245 to your 28,001. They win by 12%."
}

public static class Duel
{
    /// <summary>Within this, neither run won.</summary>
    public const double TieWithin = 0.01;
    public const int MaxAnswers = 30;

    private static readonly CultureInfo Inv = CultureInfo.InvariantCulture;

    private static readonly (string Key, string Title, string Area, Func<BenchmarkRun, int> Score)[] SectionList =
    [
        ("cpu", "CPU", "CPU speed", r => r.CpuScore),
        ("mem", "MEMORY", "memory and storage", r => r.MemScore),
        ("gpu", "GPU", "graphics", r => r.Score),
        ("ux", "EVERYDAY UX", "everyday apps", r => r.UxScore),
        ("ai", "AI", "AI", r => r.AiScore),
    ];

    private static string N(int v) => v.ToString("N0", Inv);

    /// <summary>"CPU, GPU and AI".</summary>
    private static string List(IReadOnlyList<string> items) => items.Count switch
    {
        0 => "",
        1 => items[0],
        _ => string.Join(", ", items.Take(items.Count - 1)) + " and " + items[^1],
    };

    /// <summary>A margin as a whole percentage, never more than it is, at least 1.</summary>
    private static int Pct(double fraction) => Math.Max(1, (int)Math.Floor(Math.Abs(fraction) * 100 + 1e-9));

    public static bool? Winner(int mine, int theirs)
    {
        if (theirs <= 0) return mine > 0 ? true : null;
        double margin = (double)mine / theirs - 1;
        return Math.Abs(margin) < TieWithin ? null : margin > 0;
    }

    /// <summary>[mine] answered the challenge set by [theirs].</summary>
    public static DuelDto Of(BenchmarkRun mine, BenchmarkRun theirs)
    {
        string them = theirs.DeviceModel.Trim();
        double margin = theirs.TotalScore > 0 ? (double)mine.TotalScore / theirs.TotalScore - 1 : 0;
        bool? won = Winner(mine.TotalScore, theirs.TotalScore);
        var sections = SectionList.Select(s => new DuelSection { Key = s.Key, Title = s.Title, Mine = s.Score(mine), Theirs = s.Score(theirs) }).ToList();
        // a section counts as won with a 1 % lead, like the total
        var wonAreas = SectionList.Where(s => Winner(s.Score(mine), s.Score(theirs)) == true).ToList();
        string score = $"{N(mine.TotalScore)} to {N(theirs.TotalScore)}";
        string headline, detail;
        if (won is null)
        {
            headline = $"Dead even with the {them}";
            detail = $"{score}: within 1%." + (wonAreas.Count > 0 ? $" You win in {List(wonAreas.Select(s => s.Area).ToList())}." : "");
        }
        else if (won == true)
        {
            headline = $"You beat the {them} by {Pct(margin)}%";
            detail = $"{score}. " + (wonAreas.Count == SectionList.Length ? "Faster in every section."
                : wonAreas.Count > 0 ? $"Faster in {List(wonAreas.Select(s => s.Area).ToList())}." : "Faster overall.");
        }
        else if (wonAreas.Count > 0)
        {
            // lost overall: lead with the section it won by the most
            var best = wonAreas.MaxBy(s => (double)s.Score(mine) / Math.Max(1, s.Score(theirs)))!;
            double by = (double)best.Score(mine) / Math.Max(1, best.Score(theirs)) - 1;
            headline = $"You beat the {them} in {best.Area} by {Pct(by)}%";
            detail = $"Overall the {them} leads, {N(theirs.TotalScore)} to {N(mine.TotalScore)}.";
        }
        else
        {
            var scored = SectionList.Where(s => s.Score(theirs) > 0).ToList();
            headline = $"The {them} wins this round";
            detail = $"{N(theirs.TotalScore)} to {N(mine.TotalScore)}.";
            if (scored.Count > 0)
            {
                var closest = scored.MaxBy(s => (double)s.Score(mine) / s.Score(theirs));
                int behind = Math.Max(1, (int)Math.Ceiling((1 - (double)closest.Score(mine) / closest.Score(theirs)) * 100));
                detail += $" Your closest section: {closest.Area}, within {behind}%.";
            }
        }
        return new DuelDto
        {
            Opponent = RunRef.Of(theirs), Won = won, Margin = Math.Round(margin, 4), Sections = sections,
            Headline = headline, Detail = detail,
        };
    }

    /// <summary>[answer] took the challenge set by [challenge] — told to whoever set it.</summary>
    public static ChallengeAnswer Answer(BenchmarkRun answer, BenchmarkRun challenge)
    {
        string they = answer.DeviceModel.Trim();
        bool? challengerWon = Winner(challenge.TotalScore, answer.TotalScore);
        double margin = answer.TotalScore > 0 ? (double)challenge.TotalScore / answer.TotalScore - 1 : 0;
        string score = $"{N(answer.TotalScore)} to your {N(challenge.TotalScore)}";
        string text = challengerWon switch
        {
            true => $"The {they} took your challenge: {score}. You win by {Pct(margin)}%.",
            false => $"The {they} took your challenge and won: {score}. Rematch?",
            null => $"The {they} took your challenge: {score}. Dead even.",
        };
        return new ChallengeAnswer { Answer = RunRef.Of(answer), Challenge = RunRef.Of(challenge), ChallengerWon = challengerWon, Text = text };
    }
}
