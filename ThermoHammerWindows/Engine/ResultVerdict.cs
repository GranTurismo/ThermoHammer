using System.Globalization;

namespace ThermoHammer.Engine;

// ─────────────────────────────────────────────────────────────────────────────
// RESULT VERDICT — the redesign's plain-language answer at the top of a result:
// how a run stands against the verified runs of its model (GET /benchmark/model).
// The same rules, words and test cases on Android, iOS and Windows. No Windows
// calls here (the tests run it on plain .NET).
// ─────────────────────────────────────────────────────────────────────────────

/// <summary>The verdict's state: no comparison (offline), the first of its model, a few others, or where it falls among many.</summary>
public enum VerdictState { None, First, Few, Fastest, Normal, Below }

/// <summary>The pill's colour, which always comes with its words: teal good, ink1 neutral, amber attention.</summary>
public enum VerdictTone { Good, Neutral, Attention }

/// <summary>What the verdict needs from the model's statistics: its verified runs and the quartiles of their totals.</summary>
public sealed record VerdictStats(int Runs, int Median, int P25, int P75, int Best);

/// <summary>
/// The verdict: [Others] verified runs of the model besides this one; [Pill] the line in the pill (null: no pill); [Headline] the screen's
/// title; [Better] (below typical only) how much faster a typical unit is, in %; [Note] what to do to get a comparison (offline).
/// </summary>
public sealed record Verdict(VerdictState State, int Others, string? Pill, VerdictTone Tone, string Headline, int? Better, string? Note)
{
    /// <summary>The typical-range bar shows the quartiles (many others) or just the median (a few).</summary>
    public bool ShowsBand => State is VerdictState.Fastest or VerdictState.Normal or VerdictState.Below;
    public bool ShowsMedian => ShowsBand || State == VerdictState.Few;
}

public static class ResultVerdict
{
    /// <summary>From this many other runs on, a run is placed among the quartiles; below it, compared with the median only.</summary>
    public const int ManyOthers = 5;

    /// <summary>The model's other verified runs: its runs, less this one when the server already counts it (submitted and verified).</summary>
    public static int Others(int runs, bool countedInStats) => Math.Max(0, runs - (countedInStats ? 1 : 0));

    public static VerdictState StateOf(int total, VerdictStats? stats, bool countedInStats)
    {
        if (stats == null) return VerdictState.None;
        int others = Others(stats.Runs, countedInStats);
        if (others == 0) return VerdictState.First;
        if (others < ManyOthers) return VerdictState.Few;
        if (total > stats.P75) return VerdictState.Fastest;
        if (total >= stats.P25) return VerdictState.Normal;
        return VerdictState.Below;
    }

    /// <summary>How much faster the median unit is than this run, in % (1…99): round((median ÷ total − 1) × 100).</summary>
    public static int Better(int total, int median)
    {
        if (total <= 0) return 99;
        double pct = Math.Round(((double)median / total - 1) * 100, MidpointRounding.AwayFromZero);
        return (int)Math.Clamp(pct, 1, 99);
    }

    /// <summary>"14,820 points" — the headline when there is nothing to compare with and no highlight.</summary>
    public static string ScoreLine(int total) => Num.Points(total);

    /// <summary>
    /// The verdict for a run of [total] points against its model ([stats] null: offline or the request failed). [countedInStats]: the run
    /// is submitted and verified, so the statistics already include it. [model]: the model as people call it. [firstHighlight]: the
    /// server's first highlight for this run, if any — it is the headline in every state but below typical.
    /// </summary>
    public static Verdict Of(int total, VerdictStats? stats, bool countedInStats, string model, string? firstHighlight = null)
    {
        string? highlight = string.IsNullOrWhiteSpace(firstHighlight) ? null : firstHighlight.Trim();
        var state = StateOf(total, stats, countedInStats);
        if (stats == null)
            return new Verdict(state, 0, null, VerdictTone.Neutral, highlight ?? ScoreLine(total), null,
                $"Compare with other {model}s when you're online.");
        int others = Others(stats.Runs, countedInStats);
        string MedianHeadline() => total > stats.Median ? $"Faster than the median {model}" : $"Close to a typical {model}";
        switch (state)
        {
            case VerdictState.First:
                // "first on the board" is only true once this run is on it (submitted and verified)
                return new Verdict(state, others, Pill(state, others, countedInStats), VerdictTone.Good, highlight ?? ScoreLine(total), null, null);
            case VerdictState.Few:
                return new Verdict(state, others, Pill(state, others, countedInStats), VerdictTone.Neutral, highlight ?? MedianHeadline(), null, null);
            case VerdictState.Fastest:
                return new Verdict(state, others, Pill(state, others, countedInStats), VerdictTone.Good, highlight ?? MedianHeadline(), null, null);
            case VerdictState.Normal:
                return new Verdict(state, others, Pill(state, others, countedInStats), VerdictTone.Good, highlight ?? MedianHeadline(), null, null);
            default:
                int better = Better(total, stats.Median);
                return new Verdict(state, others, Pill(state, others, countedInStats), VerdictTone.Attention,
                    $"Your {model} can do about {better}% better", better, null);
        }
    }

    /// <summary>
    /// The pill's words — never the model's name, so the pill stays on one line whatever the model is called (the name is in the title).
    /// The same strings on Android, iOS and Windows. Null: no pill (no statistics).
    /// </summary>
    public static string? Pill(VerdictState state, int others, bool countedInStats) => state switch
    {
        VerdictState.First => countedInStats ? "First of its model on the board" : "No others of this model yet",
        VerdictState.Few => others == 1 ? "1 other run of this model" : $"{others} other runs of this model",
        VerdictState.Fastest => "Among the fastest of this model",
        VerdictState.Normal => "Normal for this model",
        VerdictState.Below => "Below typical for this model",
        _ => null,
    };

    /// <summary>The PC check's verdict line: typical, below typical, or not enough runs yet (null offline).</summary>
    public static string? CheckLine(VerdictState state, string model) => state switch
    {
        VerdictState.Fastest or VerdictState.Normal => $"Performs like a typical {model}",
        VerdictState.Below => $"Below a typical {model}",
        VerdictState.First or VerdictState.Few => $"Not enough {model}s tested yet to compare",
        _ => null,
    };

    /// <summary>The typical-range bar's scale: from min(total, p25) × 0.9 to max(total, best) × 1.02.</summary>
    public static (double Min, double Max) RangeScale(int total, VerdictStats stats)
    {
        double lo = Math.Min(total, stats.P25) * 0.9, hi = Math.Max(total, stats.Best) * 1.02;
        if (hi <= lo) hi = lo + 1;
        return (lo, hi);
    }

    /// <summary>A section against the model's median for it, in % (+4 faster, −7 slower); null without a median.</summary>
    public static int? SectionDiff(int score, int? median)
    {
        if (median is not > 0) return null;
        return (int)Math.Round(((double)score / median.Value - 1) * 100, MidpointRounding.AwayFromZero);
    }

    /// <summary>"+4%", "−7%", "0%".</summary>
    public static string DiffText(int pct) => pct > 0 ? $"+{pct}%" : pct < 0 ? $"−{-pct}%" : "0%";
}

/// <summary>The stress result's "first slowdown": the first moment the speed stays below 90 % of the first minute's median for 10 seconds.</summary>
public static class StressSlowdown
{
    public const double Threshold = 0.90;
    public const int HoldMs = 10_000, FirstMinuteMs = 60_000;

    /// <summary>
    /// Seconds into the run when the speed first dropped below 90 % of the first minute's median and stayed there for at least 10
    /// seconds; null when it never did, or the samples don't cover a minute and the 10 seconds after it.
    /// </summary>
    public static int? FirstSec(IReadOnlyList<(int ElapsedMs, double Speed)> samples)
    {
        if (samples.Count < 3) return null;
        int t0 = samples[0].ElapsedMs;
        if (samples[^1].ElapsedMs - t0 < FirstMinuteMs + HoldMs) return null;
        var first = samples.Where(s => s.ElapsedMs - t0 <= FirstMinuteMs).Select(s => s.Speed).ToList();
        double median = StressCurve.Median(first);
        if (median <= 0) return null;
        double limit = median * Threshold;
        int? since = null;
        foreach (var (ms, speed) in samples)
        {
            if (speed < limit)
            {
                since ??= ms;
                if (ms - since.Value >= HoldMs) return (since.Value - t0) / 1000;
            }
            else since = null;
        }
        return null;
    }

    /// <summary>"6:40".</summary>
    public static string Clock(int sec) => $"{sec / 60}:{sec % 60:00}";
}
