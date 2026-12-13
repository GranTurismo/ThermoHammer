using System.Globalization;
using System.Text.RegularExpressions;

namespace ThermoHammer.Engine;

// ─────────────────────────────────────────────────────────────────────────────
// THE "SIMPLER, CLEARER" DESIGN — the words and the numbers behind its screens, kept out of the
// UI so they can be tested on plain .NET (no Windows calls here; the unit tests compile this
// file as it is): Home's one status line, the running screen's percent, time left and five
// steps, the result's verdict bar and status row, the heat test's verdict and chart math, the
// rankings' own-place card and its short list, My PC's score sparkline.
// Nothing here invents a number: each function turns what the app already has into words.
// ─────────────────────────────────────────────────────────────────────────────

// ── Home ──

/// <summary>One sentence about how ready the PC is: [Fine] is a mint dot, otherwise an amber one. Advice only, it never blocks Start.</summary>
public sealed record StatusLine(string Text, bool Fine);

public static class HomeStatus
{
    private static readonly CultureInfo Inv = CultureInfo.InvariantCulture;

    /// <summary>
    /// "Ready to test: cool (29 °C) and plugged in", or the first thing worth fixing: battery saver or a power mode that slows the processor,
    /// a laptop on a low or unplugged battery, a PC that is warm. A desktop (no battery) is never asked to plug in; no temperature means none is shown.
    /// </summary>
    public static StatusLine Of(ThermalLevel thermal, double? tempC, bool hasBattery, bool onAc, int? batteryPct, bool batterySaver, bool lowPower)
    {
        if (lowPower)
            return new(batterySaver
                ? "Battery saver is on and slows the processor. Turn it off for a fair result."
                : "Best power efficiency is on and slows the processor. Change the power mode for a fair result.", false);
        if (hasBattery && !onAc)
            return batteryPct is < 20
                ? new($"Battery at {batteryPct}%. Plug in before you start.", false)
                : new("On battery. Plug in for a full-speed result.", false);
        string at = tempC is { } t ? $" ({t.ToString("0", Inv)} °C)" : "";
        if (thermal != ThermalLevel.Nominal)
        {
            string how = thermal == ThermalLevel.Fair ? "Warm" : thermal == ThermalLevel.Serious ? "Hot" : "Very hot";
            return new($"{how} right now{at}. The test waits for it to cool first.", false);
        }
        return new($"Ready to test: cool{at}{(hasBattery ? " and plugged in" : "")}", true);
    }
}

// ── Running ──

public enum StepState { Done, Now, Next, Waiting }

/// <summary>One of the running screen's steps: a section in plain words and where it stands.</summary>
public sealed record StepRow(string Key, string Name, StepState State)
{
    /// <summary>"Done", "Testing now", "Next" or "Waiting".</summary>
    public string Word => State switch { StepState.Done => "Done", StepState.Now => "Testing now", StepState.Next => "Next", _ => "Waiting" };
}

public static class RunProgress
{
    /// <summary>Whole percent of the run's planned time that is done, 0…100 (never rounded up to 100 before it is).</summary>
    public static int Percent(double doneSeconds, double totalSeconds) =>
        totalSeconds <= 0 ? 0 : (int)Math.Clamp(Math.Floor(doneSeconds / totalSeconds * 100), 0, 100);

    /// <summary>
    /// What is left, in words that do not flicker: whole minutes, rounded ("About 3 min left"), "Less than a minute left" under 45 seconds,
    /// "Almost done" at 0. The pauses between tests are not timed, so this is "about", never to the second.
    /// </summary>
    public static string TimeLeft(double seconds)
    {
        if (seconds <= 0) return "Almost done";
        if (seconds < 45) return "Less than a minute left";
        int minutes = Math.Max(1, (int)Math.Round(seconds / 60, MidpointRounding.AwayFromZero));
        return $"About {minutes} min left";
    }
}

public static class RunSteps
{
    /// <summary>The benchmark's sections in the order Windows runs them, with the words the design uses.</summary>
    public static readonly (string Key, string Name)[] All =
    [
        ("cpu", "Processor"), ("mem", "Memory"), ("gpu", "Graphics"), ("ux", "Smoothness"), ("ai", "AI features"),
    ];

    /// <summary>
    /// The steps with their states. [fractions]: how far each of the five sections is, 0…1; [current]: the section being tested now (-1 between
    /// tests); [preparing]: the PC is still cooling to a fair start (nothing is being tested); [planned]: which sections this run has (null: all).
    /// Done when finished; Now is the section being tested (between tests: one that is part-way); Next is the first not yet done after it; the rest wait.
    /// </summary>
    public static List<StepRow> Build(IReadOnlyList<double> fractions, int current, bool preparing, IReadOnlyList<bool>? planned = null)
    {
        bool In(int i) => planned == null || (i < planned.Count && planned[i]);
        double F(int i) => i < fractions.Count ? fractions[i] : 0;
        int now = -1;
        if (!preparing)
        {
            if (current >= 0 && current < All.Length && In(current) && F(current) < 1) now = current;
            else for (int i = 0; i < All.Length; i++) if (In(i) && F(i) > 0 && F(i) < 1) { now = i; break; }
        }
        int next = -1;
        for (int i = Math.Max(0, now + 1); i < All.Length; i++) if (In(i) && F(i) < 1) { next = i; break; }
        var rows = new List<StepRow>();
        for (int i = 0; i < All.Length; i++)
        {
            if (!In(i)) continue;
            var state = F(i) >= 1 ? StepState.Done : i == now ? StepState.Now : i == next ? StepState.Next : StepState.Waiting;
            rows.Add(new StepRow(All[i].Key, All[i].Name, state));
        }
        return rows;
    }

    /// <summary>The sections this run has: a section with no planned seconds is not shown (checks that run only some sections).</summary>
    public static bool[] Planned(IReadOnlyList<int> secondsPerSection) =>
        Enumerable.Range(0, All.Length).Select(i => i < secondsPerSection.Count && secondsPerSection[i] > 0).ToArray();
}

public static class RunHeat
{
    /// <summary>Windows reports a thermal level rather than a temperature on most PCs: "fine", "warm", "hot", "very hot".</summary>
    public static string Word(ThermalLevel t) => t switch
    {
        ThermalLevel.Fair => "warm", ThermalLevel.Serious => "hot", ThermalLevel.Critical => "very hot", _ => "fine",
    };
}

// ── Result ──

public static class ResultGauge
{
    /// <summary>
    /// Where "You" sits on the Slower · Typical · Faster bar, 0…1: a position, not a percentage. The model's quartiles are the marks the bar
    /// is made of — the 25th at a quarter, the median in the middle, the 75th at three quarters, its best run at the end — and the run is
    /// placed between them. With only a median known ([band] false) the median is the middle and the bar runs from half of it to its best.
    /// </summary>
    public static double Position(int total, VerdictStats s, bool band)
    {
        if (total <= 0) return 0;
        if (s.Median <= 0) return 0.5;
        var knots = new List<(double x, double y)>();
        if (band && s.P25 > 0 && s.P75 >= s.P25)
        {
            double best = Math.Max(s.Best, s.P75);
            knots.AddRange([(s.P25 * 0.5, 0), (s.P25, 0.25), (s.Median, 0.5), (s.P75, 0.75), (best, 1)]);
        }
        else
        {
            double best = s.Best > s.Median ? s.Best : s.Median * 1.5;
            knots.AddRange([(s.Median * 0.5, 0), (s.Median, 0.5), (best, 1)]);
        }
        // strictly increasing x: a tie keeps the higher mark
        var marks = new List<(double x, double y)>();
        foreach (var k in knots.OrderBy(k => k.x).ThenBy(k => k.y))
        {
            if (marks.Count > 0 && Math.Abs(marks[^1].x - k.x) < 1e-9) marks[^1] = (k.x, Math.Max(marks[^1].y, k.y));
            else marks.Add(k);
        }
        if (total <= marks[0].x) return 0;
        if (total >= marks[^1].x) return 1;
        for (int i = 1; i < marks.Count; i++)
        {
            if (total > marks[i].x) continue;
            double f = (total - marks[i - 1].x) / (marks[i].x - marks[i - 1].x);
            return Math.Clamp(marks[i - 1].y + f * (marks[i].y - marks[i - 1].y), 0, 1);
        }
        return 1;
    }
}

/// <summary>The server's "Faster than 82% of PCs tested" line, cut into its parts so the number can be set in mint.</summary>
public sealed record FasterLine(string Before, string Percent, string After)
{
    public int Value => int.Parse(Percent.TrimEnd('%'), CultureInfo.InvariantCulture);
    public string Text => Before + Percent + After;
}

public static class FasterThanLine
{
    private static readonly Regex Pattern = new(@"^(\s*Faster than )(\d{1,3}%)(.*)$", RegexOptions.CultureInvariant | RegexOptions.IgnoreCase);

    /// <summary>Cuts "Faster than 64% of Galaxy A55 phones" into "Faster than ", "64%", " of Galaxy A55 phones"; null for any other text or a number over 100.</summary>
    public static FasterLine? Parse(string? text)
    {
        if (string.IsNullOrWhiteSpace(text)) return null;
        var m = Pattern.Match(text.Trim());
        if (!m.Success) return null;
        var line = new FasterLine(m.Groups[1].Value, m.Groups[2].Value, m.Groups[3].Value);
        return line.Value <= 100 ? line : null;
    }

    /// <summary>
    /// The run's own "Faster than N%" line among the server's highlights: the highest N of those about the run as a whole (a section's or a test's line,
    /// kind "section", says little about the run), in the server's words. Null when none says a percentage.
    /// </summary>
    public static FasterLine? Pick(IEnumerable<Highlight>? highlights)
    {
        FasterLine? best = null;
        foreach (var h in highlights ?? [])
        {
            if (string.Equals(h.Kind, "section", StringComparison.OrdinalIgnoreCase)) continue;
            if (Parse(h.Text) is { } line && (best == null || line.Value > best.Value)) best = line;
        }
        return best;
    }
}

/// <summary>The result's plain words: the status pill, the headline, the one sentence and the conditions line (no "median", no "verified runs").</summary>
public static class ResultWords
{
    /// <summary>
    /// The pill: "Running great", "Running normally", "Slower than usual"; the first runs of a model keep the verdict's own words ("No others of
    /// this model yet"); null with nothing to compare with.
    /// </summary>
    public static string? Pill(VerdictState state, string? verdictPill) => state switch
    {
        VerdictState.Fastest => "Running great",
        VerdictState.Normal => "Running normally",
        VerdictState.Below => "Slower than usual",
        VerdictState.First or VerdictState.Few => verdictPill,
        _ => null,
    };

    /// <summary>
    /// The headline when the server sent no "Faster than N%" line and no highlight of its own. [median]: the model's, for the sides of "typical";
    /// [better]: how much faster a typical unit is (below typical only); [counted]: this run is on the board, so it is "the first".
    /// </summary>
    public static string Headline(VerdictState state, int total, int median, string model, int? better, bool counted) => state switch
    {
        VerdictState.Fastest => $"Faster than most {model}s",
        VerdictState.Normal or VerdictState.Few => total > median ? $"Faster than a typical {model}" : $"Close to a typical {model}",
        VerdictState.Below => $"Your {model} can do about {better ?? 1}% better",
        VerdictState.First => counted ? $"The first {model} in the rankings" : $"No other {model} tested yet",
        _ => "",
    };

    /// <summary>The one plain sentence in the card. [others]: the model's other runs.</summary>
    public static string Sentence(VerdictState state, string device, string model, int others, bool counted) => state switch
    {
        VerdictState.Fastest => $"Nothing is wrong. Your {device} scores higher than most {model}s.",
        VerdictState.Normal => $"Nothing is wrong. Your {device} scores like most {model}s.",
        VerdictState.Below => $"Your {device} scores below most {model}s. Here is what may be slowing it down.",
        VerdictState.Few => $"Only {others} other {model}{(others == 1 ? "" : "s")} tested so far, so this comparison is rough.",
        VerdictState.First => counted ? $"Yours is the first {model} in the rankings." : $"No other {model} has been tested yet, so there is nothing to compare with.",
        _ => $"Compare with other {model}s when you're online.",
    };

    /// <summary>The quiet line under it: what the run recorded about its conditions. A run with none of the flags was made in normal conditions.</summary>
    public static string Conditions(bool normal, string? os) =>
        normal ? (string.IsNullOrWhiteSpace(os) ? "Tested in normal conditions" : $"Tested in normal conditions · {os}") : "";
}

public enum RankState { Sent, Sending, Failed, WaitingOnline, NotSent, NotRanked }

/// <summary>The result's status row under the verdict: what happened to the run and the one action that goes with it (null: none).</summary>
public sealed record RankStatus(RankState State, string Text, string? Action)
{
    /// <summary>The row shows the good news in mint (a check), everything else is quiet.</summary>
    public bool Good => State == RankState.Sent;
}

public static class ResultStatus
{
    /// <summary>
    /// [submitted]: it is on the board; [submitting]: it is going there now; [failed]: the last send failed; [complete]/[verified]: what the rankings
    /// ask of a run; [online]; [autoSends]: this run would go by itself (a run just finished, the switch on) — an earlier run opened from My PC never does.
    /// </summary>
    public static RankStatus Of(bool submitted, bool submitting, bool failed, bool complete, bool verified, bool online, bool autoSends)
    {
        if (submitted) return new(RankState.Sent, "Added to the rankings", "Change");
        if (submitting) return new(RankState.Sending, "Adding to the rankings…", null);
        if (!complete) return new(RankState.NotRanked, "Not in the rankings: not every test ran", null);
        if (!verified) return new(RankState.NotRanked, "Not in the rankings: only verified runs go there", null);
        if (failed) return new(RankState.Failed, "Couldn't add it to the rankings", "Try again");
        if (!online) return autoSends
            ? new(RankState.WaitingOnline, "Will be added when you are online", "Change")
            : new(RankState.NotSent, "Not in the rankings. Add it when you are online", null);
        // online, verified, not sent: a run that goes by itself is being handed over this moment; otherwise it waits for the Add it button
        return autoSends ? new(RankState.Sending, "Adding to the rankings…", null) : new(RankState.NotSent, "Not in the rankings", "Add it");
    }
}

// ── Heat test result ──

public enum HeatVerdict { HoldsUp, SlowsALittle, SlowsALot }

public static class HeatWords
{
    /// <summary>The line the stress test has always drawn for "it slowed down": below 90 % of its starting speed (<see cref="StressSlowdown.Threshold"/>).</summary>
    public const double HoldsUpAt = 90;
    /// <summary>Below this share of its speed kept, it slows a lot.</summary>
    public const double SlowsALittleAt = 75;

    public static HeatVerdict Verdict(double keptPercent) =>
        keptPercent >= HoldsUpAt ? HeatVerdict.HoldsUp : keptPercent >= SlowsALittleAt ? HeatVerdict.SlowsALittle : HeatVerdict.SlowsALot;

    public static string Pill(HeatVerdict v) => v switch
    {
        HeatVerdict.HoldsUp => "Holds up well", HeatVerdict.SlowsALittle => "Slows a little", _ => "Slows a lot",
    };

    /// <summary>"of its speed kept after 5 minutes at full power" (all cores) or "… on one core".</summary>
    public static string KeptLine(int minutes, bool allCores) =>
        $"of its speed kept after {minutes} minute{(minutes == 1 ? "" : "s")} {(allCores ? "at full power" : "on one core")}";

    /// <summary>Seconds into the run as a short label: "40 s", "8 min" (to the nearest minute).</summary>
    public static string Minutes(int seconds) =>
        seconds < 60 ? $"{seconds} s" : $"{(int)Math.Round(seconds / 60.0, MidpointRounding.AwayFromZero)} min";

    /// <summary>The hottest thermal level of the run in a word, as Windows reports it.</summary>
    public static string Hottest(ThermalLevel t) => t switch
    {
        ThermalLevel.Fair => "Warm", ThermalLevel.Serious => "Hot", ThermalLevel.Critical => "Very hot", _ => "Cool",
    };
}

/// <summary>The point math of the heat result's "Speed over time" chart: which percentages the axis shows and where a sample lands.</summary>
public static class HeatChartMath
{
    /// <summary>The bottom of the axis: 80 % unless the curve goes lower, then the multiple of 20 under its lowest point (60, 40, …, 0).</summary>
    public static int AxisLow(double lowestPercent) =>
        lowestPercent >= 80 ? 80 : Math.Max(0, (int)(Math.Floor(Math.Max(0, lowestPercent) / 20) * 20));

    /// <summary>The three gridlines, top to bottom: 100, the middle one, and <see cref="AxisLow"/> (100 · 90 · 80).</summary>
    public static int[] Gridlines(double lowestPercent)
    {
        int lo = AxisLow(lowestPercent);
        return [100, (100 + lo) / 2, lo];
    }

    /// <summary>Y of a percentage between [top] (100 %) and [bottom] ([low] %); outside the axis it is held at the edge.</summary>
    public static double Y(double percent, double low, double top, double bottom) =>
        top + (bottom - top) * (100 - Math.Clamp(percent, low, 100)) / Math.Max(1e-9, 100 - low);

    /// <summary>X of a time between [left] (0) and [right] ([endSeconds]).</summary>
    public static double X(double seconds, double endSeconds, double left, double right) =>
        left + (right - left) * Math.Clamp(endSeconds <= 0 ? 0 : seconds / endSeconds, 0, 1);

    /// <summary>
    /// The curve in two parts: mint until the slowdown starts, ember from there on (the part from the slowdown shares the last mint sample, so the
    /// line is whole). Without a slowdown, or one past the end of the curve, it is all mint.
    /// </summary>
    public static (List<(double sec, double pct)> Mint, List<(double sec, double pct)> Ember) Split(IReadOnlyList<(double sec, double pct)> curve, int? slowdownSec)
    {
        var mint = new List<(double, double)>();
        var ember = new List<(double, double)>();
        if (slowdownSec is not { } s || curve.Count == 0 || curve[^1].sec <= s) { mint.AddRange(curve); return (mint, ember); }
        foreach (var p in curve)
        {
            if (p.sec <= s) mint.Add(p);
            else
            {
                if (ember.Count == 0 && mint.Count > 0) ember.Add(mint[^1]);
                ember.Add(p);
            }
        }
        return (mint, ember);
    }
}

// ── Rankings ──

/// <summary>One row of the rankings' short list: the [Index] into the sorted board, and whether the "···" gap sits before it.</summary>
public sealed record RankItem(int Index, bool GapBefore);

public static class RankingWindow
{
    /// <summary>"Top 16%": the place as a share of the board, rounded, at least 1.</summary>
    public static int TopPercent(int rank, int total) =>
        total <= 0 ? 100 : Math.Clamp((int)Math.Round(rank * 100.0 / total, MidpointRounding.AwayFromZero), 1, 100);

    /// <summary>
    /// The short list: the first [head] places, then — when this PC is further down — a gap and its own row with the one below it (the one above
    /// when it is last). A PC near the top gets the list straight through to the row under its own. [own]: its index in the board (null: not on it).
    /// </summary>
    public static List<RankItem> Build(int total, int? own, int head = 4)
    {
        var items = new List<RankItem>();
        if (total <= 0) return items;
        if (own is not { } o || o < 0 || o >= total)
        {
            for (int i = 0; i < Math.Min(total, head + 2); i++) items.Add(new RankItem(i, false));
            return items;
        }
        int start = o == total - 1 && o > 0 ? o - 1 : o, end = Math.Min(total - 1, o + 1);
        if (start <= head)
        {
            for (int i = 0; i <= end; i++) items.Add(new RankItem(i, false));
            return items;
        }
        for (int i = 0; i < head; i++) items.Add(new RankItem(i, false));
        for (int i = start; i <= end; i++) items.Add(new RankItem(i, i == start));
        return items;
    }

    /// <summary>A row's bar as a share of the longest, 0…1 (a board with no scores has no bars).</summary>
    public static double Bar(double value, double max) => max <= 0 ? 0 : Math.Clamp(value / max, 0, 1);

    /// <summary>The stays-fast bar: speed kept from 80 % (empty) to 100 % (full), as the design draws it.</summary>
    public static double KeptBar(double keptPercent) => Math.Clamp((keptPercent - 80) / 20, 0, 1);
}

// ── My PC ──

public static class ScoresSpark
{
    /// <summary>
    /// The score line's points, oldest first, evenly spaced between [left] and [right], the lowest score near the bottom of [top]…[bottom] and the
    /// highest near the top (15 % of room above and below); one run is a dot in the middle.
    /// </summary>
    public static List<(double x, double y)> Points(IReadOnlyList<double> values, double left, double right, double top, double bottom)
    {
        var pts = new List<(double, double)>();
        if (values.Count == 0) return pts;
        double lo = values.Min(), hi = values.Max(), span = hi - lo, pad = span > 0 ? span * 0.15 : Math.Max(1, hi * 0.05);
        double yLo = lo - pad, yHi = hi + pad;
        for (int i = 0; i < values.Count; i++)
        {
            double x = values.Count == 1 ? (left + right) / 2 : left + (right - left) * i / (values.Count - 1);
            double y = bottom - (bottom - top) * (values[i] - yLo) / (yHi - yLo);
            pts.Add((x, y));
        }
        return pts;
    }

    /// <summary>The month under the first run of each month ("Oct", "Nov", "Dec"), as (index, label); at most [max], the first and last kept.</summary>
    public static List<(int index, string label)> Months(IReadOnlyList<DateTime> dates, int max = 4)
    {
        var all = new List<(int, string)>();
        string? last = null;
        for (int i = 0; i < dates.Count; i++)
        {
            string m = dates[i].ToString("MMM", CultureInfo.InvariantCulture);
            if (m == last) continue;
            last = m;
            all.Add((i, m));
        }
        while (all.Count > max) all.RemoveAt(all.Count / 2);
        return all;
    }
}
