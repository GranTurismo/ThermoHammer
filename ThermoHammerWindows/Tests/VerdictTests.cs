using ThermoHammer.Engine;

namespace ThermoHammer.Tests;

/// <summary>The redesign's result verdict — the shared test cases of all platforms, then the words and the smaller helpers.</summary>
public class VerdictTests
{
    private const string Model = "ThinkPad X1";
    private static readonly VerdictStats Twenty = new(Runs: 20, Median: 14410, P25: 13900, P75: 15300, Best: 16800);

    // ── the cases every platform shares: p25 13900, median 14410, p75 15300, others 20 ──

    [Theory]
    [InlineData(15400, VerdictState.Fastest)]
    [InlineData(15300, VerdictState.Normal)]
    [InlineData(14000, VerdictState.Normal)]
    [InlineData(13900, VerdictState.Normal)]
    [InlineData(11240, VerdictState.Below)]
    public void Shared_cases_with_twenty_others(int total, VerdictState expected)
    {
        Assert.Equal(expected, ResultVerdict.StateOf(total, Twenty, countedInStats: false));
        Assert.Equal(expected, ResultVerdict.Of(total, Twenty, false, Model).State);
    }

    [Fact]
    public void Below_typical_says_how_much_better_28()
    {
        var v = ResultVerdict.Of(11240, Twenty, false, Model);
        Assert.Equal(VerdictState.Below, v.State);
        Assert.Equal(28, v.Better);
        Assert.Equal("Below typical for this model", v.Pill);
        Assert.Equal(VerdictTone.Attention, v.Tone);
        Assert.Equal("Your ThinkPad X1 can do about 28% better", v.Headline);
    }

    [Fact]
    public void Shared_case_others_0_is_first()
    {
        var v = ResultVerdict.Of(14000, Twenty with { Runs = 0 }, false, Model);
        Assert.Equal(VerdictState.First, v.State);
        Assert.Equal("No others of this model yet", v.Pill);
        Assert.Equal(VerdictTone.Good, v.Tone);
        // once this run is on the board (submitted and verified), it is the first
        Assert.Equal("First of its model on the board", ResultVerdict.Of(14000, Twenty with { Runs = 1 }, true, Model).Pill);
    }

    [Fact]
    public void Shared_case_others_4_is_few()
    {
        var v = ResultVerdict.Of(14000, Twenty with { Runs = 4 }, false, Model);
        Assert.Equal(VerdictState.Few, v.State);
        Assert.Equal("4 other runs of this model", v.Pill);
        Assert.Equal(VerdictTone.Neutral, v.Tone);
    }

    [Fact]
    public void Shared_case_stats_null_is_none()
    {
        var v = ResultVerdict.Of(14000, null, false, Model);
        Assert.Equal(VerdictState.None, v.State);
        Assert.Null(v.Pill);
        Assert.Equal("14,000 points", v.Headline);
        Assert.Equal("Compare with other ThinkPad X1s when you're online.", v.Note);
    }

    // ── others: the run itself is taken out once the server counts it ──

    [Fact]
    public void A_submitted_verified_run_is_not_its_own_other()
    {
        Assert.Equal(20, ResultVerdict.Others(20, countedInStats: false));
        Assert.Equal(19, ResultVerdict.Others(20, countedInStats: true));
        Assert.Equal(0, ResultVerdict.Others(0, countedInStats: true));
        // the only run of its model, already on the board: still the first
        Assert.Equal(VerdictState.First, ResultVerdict.StateOf(14000, Twenty with { Runs = 1 }, countedInStats: true));
        // five runs including this one: four others, still a few
        Assert.Equal(VerdictState.Few, ResultVerdict.StateOf(14000, Twenty with { Runs = 5 }, countedInStats: true));
        Assert.Equal(VerdictState.Normal, ResultVerdict.StateOf(14000, Twenty with { Runs = 5 }, countedInStats: false));
    }

    [Fact]
    public void One_other_run_is_singular()
    {
        Assert.Equal("1 other run of this model", ResultVerdict.Of(14000, Twenty with { Runs = 1 }, false, Model).Pill);
    }

    [Fact]
    public void The_pill_never_names_the_model()
    {
        // the A1 table: the same strings on every platform
        Assert.Equal("First of its model on the board", ResultVerdict.Pill(VerdictState.First, 0, countedInStats: true));
        Assert.Equal("No others of this model yet", ResultVerdict.Pill(VerdictState.First, 0, countedInStats: false));
        Assert.Equal("1 other run of this model", ResultVerdict.Pill(VerdictState.Few, 1, false));
        Assert.Equal("3 other runs of this model", ResultVerdict.Pill(VerdictState.Few, 3, false));
        Assert.Equal("Among the fastest of this model", ResultVerdict.Pill(VerdictState.Fastest, 20, false));
        Assert.Equal("Normal for this model", ResultVerdict.Pill(VerdictState.Normal, 20, false));
        Assert.Equal("Below typical for this model", ResultVerdict.Pill(VerdictState.Below, 20, false));
        Assert.Null(ResultVerdict.Pill(VerdictState.None, 0, false));
        // a long model name changes no pill
        const string longName = "ASUS ROG Zephyrus G16 GU605MV-QR123W Special Edition";
        foreach (int total in new[] { 15400, 14000, 11240 })
            Assert.DoesNotContain("Zephyrus", ResultVerdict.Of(total, Twenty, false, longName).Pill);
        Assert.DoesNotContain("Zephyrus", ResultVerdict.Of(14000, Twenty with { Runs = 2 }, false, longName).Pill);
        Assert.DoesNotContain("Zephyrus", ResultVerdict.Of(14000, Twenty with { Runs = 0 }, false, longName).Pill);
    }

    // ── headlines ──

    [Fact]
    public void Headline_is_the_first_highlight_except_below_typical()
    {
        const string h = "The fastest Ryzen 7 PC tested this week";
        Assert.Equal(h, ResultVerdict.Of(15400, Twenty, false, Model, h).Headline);
        Assert.Equal(h, ResultVerdict.Of(14000, Twenty, false, Model, h).Headline);
        Assert.Equal(h, ResultVerdict.Of(14000, Twenty with { Runs = 2 }, false, Model, h).Headline);
        Assert.Equal(h, ResultVerdict.Of(14000, Twenty with { Runs = 0 }, false, Model, h).Headline);
        Assert.Equal(h, ResultVerdict.Of(14000, null, false, Model, h).Headline);
        Assert.Equal("Your ThinkPad X1 can do about 28% better", ResultVerdict.Of(11240, Twenty, false, Model, h).Headline);
    }

    [Fact]
    public void Without_a_highlight_the_headline_compares_with_the_median()
    {
        Assert.Equal("Faster than the median ThinkPad X1", ResultVerdict.Of(15400, Twenty, false, Model).Headline);
        Assert.Equal("Faster than the median ThinkPad X1", ResultVerdict.Of(14411, Twenty, false, Model).Headline);
        Assert.Equal("Close to a typical ThinkPad X1", ResultVerdict.Of(14410, Twenty, false, Model).Headline);
        Assert.Equal("Close to a typical ThinkPad X1", ResultVerdict.Of(13900, Twenty, false, Model).Headline);
        Assert.Equal("Among the fastest of this model", ResultVerdict.Of(15400, Twenty, false, Model).Pill);
        Assert.Equal("Normal for this model", ResultVerdict.Of(14000, Twenty, false, Model).Pill);
        // a blank highlight is no highlight
        Assert.Equal("Close to a typical ThinkPad X1", ResultVerdict.Of(14000, Twenty, false, Model, "  ").Headline);
    }

    [Fact]
    public void Better_is_clamped_to_1_to_99()
    {
        Assert.Equal(28, ResultVerdict.Better(11240, 14410));
        Assert.Equal(1, ResultVerdict.Better(13899, 13900));
        Assert.Equal(99, ResultVerdict.Better(1000, 14410));
        Assert.Equal(99, ResultVerdict.Better(0, 14410));
    }

    // ── the PC check's line ──

    [Fact]
    public void Check_line_follows_the_state()
    {
        Assert.Equal("Performs like a typical ThinkPad X1", ResultVerdict.CheckLine(VerdictState.Fastest, Model));
        Assert.Equal("Performs like a typical ThinkPad X1", ResultVerdict.CheckLine(VerdictState.Normal, Model));
        Assert.Equal("Below a typical ThinkPad X1", ResultVerdict.CheckLine(VerdictState.Below, Model));
        Assert.Equal("Not enough ThinkPad X1s tested yet to compare", ResultVerdict.CheckLine(VerdictState.Few, Model));
        Assert.Equal("Not enough ThinkPad X1s tested yet to compare", ResultVerdict.CheckLine(VerdictState.First, Model));
        Assert.Null(ResultVerdict.CheckLine(VerdictState.None, Model));
    }

    // ── the typical-range bar and the section bars ──

    [Fact]
    public void Range_scale_spans_the_run_the_quartiles_and_the_best()
    {
        var (lo, hi) = ResultVerdict.RangeScale(15400, Twenty);
        Assert.Equal(13900 * 0.9, lo, 6);
        Assert.Equal(16800 * 1.02, hi, 6);
        (lo, hi) = ResultVerdict.RangeScale(11240, Twenty);
        Assert.Equal(11240 * 0.9, lo, 6);
        (lo, hi) = ResultVerdict.RangeScale(18000, Twenty);
        Assert.Equal(18000 * 1.02, hi, 6);
    }

    [Fact]
    public void Section_diff_against_the_model_median()
    {
        Assert.Equal(4, ResultVerdict.SectionDiff(9360, 9000));
        Assert.Equal(-7, ResultVerdict.SectionDiff(8370, 9000));
        Assert.Equal(0, ResultVerdict.SectionDiff(9000, 9000));
        Assert.Null(ResultVerdict.SectionDiff(9000, null));
        Assert.Null(ResultVerdict.SectionDiff(9000, 0));
        Assert.Equal("+4%", ResultVerdict.DiffText(4));
        Assert.Equal("−7%", ResultVerdict.DiffText(-7));
        Assert.Equal("0%", ResultVerdict.DiffText(0));
    }

    // ── the stress result's first slowdown ──

    private static List<(int, double)> Samples(int seconds, Func<int, double> speed) =>
        Enumerable.Range(0, seconds + 1).Select(s => (s * 1000, speed(s))).ToList();

    [Fact]
    public void First_slowdown_is_where_the_speed_stays_low_for_10_seconds()
    {
        // full speed for 400 s, then 80 %
        var s = Samples(600, t => t < 400 ? 100 : 80);
        Assert.Equal(400, StressSlowdown.FirstSec(s));
        Assert.Equal("6:40", StressSlowdown.Clock(400));
    }

    [Fact]
    public void A_short_dip_is_not_a_slowdown()
    {
        // 5 seconds at 70 % at 120 s, then full speed until 300 s, then 85 % for good
        var s = Samples(600, t => t is >= 120 and < 125 ? 70 : t < 300 ? 100 : 85);
        Assert.Equal(300, StressSlowdown.FirstSec(s));
    }

    [Fact]
    public void No_slowdown_or_too_short_a_run_has_none()
    {
        Assert.Null(StressSlowdown.FirstSec(Samples(600, _ => 100)));
        Assert.Null(StressSlowdown.FirstSec(Samples(600, t => t < 300 ? 100 : 91)));
        Assert.Null(StressSlowdown.FirstSec(Samples(65, t => t < 10 ? 100 : 50)));
        Assert.Null(StressSlowdown.FirstSec([]));
    }
}
