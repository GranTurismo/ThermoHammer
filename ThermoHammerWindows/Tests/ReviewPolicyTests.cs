using ThermoHammer.Engine;

namespace ThermoHammer.Tests;

/// <summary>The store-rating ask: only after a verified, complete run with good news on screen, with a gap between asks and a cap — the phones' rule.</summary>
public class ReviewPolicyTests
{
    private static readonly DateTimeOffset Now = DateTimeOffset.FromUnixTimeSeconds(1_800_000_000);

    private static bool Ask(double? daysAgo = null, int asks = 0, bool rated = false, bool verified = true, bool complete = true, bool pleased = true) =>
        ReviewPolicy.ShouldAsk(Now, daysAgo is { } d ? Now - TimeSpan.FromDays(d) : null, asks, rated, verified, complete, pleased);

    [Fact]
    public void Asks_after_the_first_good_run() => Assert.True(Ask());

    [Fact]
    public void Never_after_an_unverified_run() => Assert.False(Ask(verified: false));

    [Fact]
    public void Never_after_a_run_with_a_part_missing() => Assert.False(Ask(complete: false));

    [Fact]
    public void Never_again_once_the_user_rated() => Assert.False(Ask(daysAgo: 400, asks: 1, rated: true));

    [Fact]
    public void Waits_out_the_gap()
    {
        Assert.False(Ask(daysAgo: 1, asks: 1));
        Assert.False(Ask(daysAgo: 119, asks: 1));
        Assert.False(ReviewPolicy.ShouldAsk(Now, Now - ReviewPolicy.MinGap + TimeSpan.FromSeconds(1), 1, false, true, true, true));
    }

    [Fact]
    public void Asks_again_once_the_gap_is_over()
    {
        Assert.True(ReviewPolicy.ShouldAsk(Now, Now - ReviewPolicy.MinGap, 1, false, true, true, true));
        Assert.True(Ask(daysAgo: 200, asks: 2));
    }

    [Fact]
    public void Stops_after_three_asks()
    {
        Assert.False(Ask(daysAgo: 400, asks: ReviewPolicy.MaxAsks));
        Assert.False(Ask(daysAgo: 400, asks: ReviewPolicy.MaxAsks + 1));
    }

    [Fact]
    public void A_clock_set_back_counts_as_too_soon() => Assert.False(Ask(daysAgo: -5, asks: 1));

    [Fact]
    public void The_gap_is_four_months() => Assert.Equal(TimeSpan.FromDays(120), ReviewPolicy.MinGap);

    // ── the happy moment: ask only when the result on screen is good news (the same cases on Android and iOS) ──

    private static Highlight Line(string text, string kind = "board") => new(text, text, kind);

    [Fact]
    public void Pleased_with_a_normal_result() => Assert.True(ReviewPolicy.Pleased(VerdictState.Normal, null, null));

    [Fact]
    public void Pleased_with_one_of_the_fastest() => Assert.True(ReviewPolicy.Pleased(VerdictState.Fastest, null, null));

    [Fact]
    public void Not_pleased_below_typical_with_nothing_else_to_say() => Assert.False(ReviewPolicy.Pleased(VerdictState.Below, null, null));

    [Fact]
    public void Pleased_below_typical_when_a_duel_was_won() => Assert.True(ReviewPolicy.Pleased(VerdictState.Below, null, duelWon: true));

    [Fact]
    public void Pleased_as_the_first_of_a_model_with_a_faster_than_line() => Assert.True(ReviewPolicy.Pleased(VerdictState.First, 70, null));

    [Fact]
    public void Not_pleased_with_faster_than_49_and_a_lost_duel() => Assert.False(ReviewPolicy.Pleased(VerdictState.First, 49, duelWon: false));

    [Fact]
    public void Pleased_with_faster_than_50_when_only_a_few_others_ran() => Assert.True(ReviewPolicy.Pleased(VerdictState.Few, 50, null));

    [Fact]
    public void Not_pleased_with_a_few_others_and_nothing_else() => Assert.False(ReviewPolicy.Pleased(VerdictState.Few, null, null));

    [Theory]
    [InlineData(VerdictState.None)]
    [InlineData(VerdictState.First)]
    [InlineData(VerdictState.Few)]
    [InlineData(VerdictState.Below)]
    public void A_tie_or_a_lost_duel_is_no_good_news_by_itself(VerdictState verdict)
    {
        Assert.False(ReviewPolicy.Pleased(verdict, null, duelWon: false));
        Assert.False(ReviewPolicy.Pleased(verdict, null, duelWon: null));
    }

    [Fact]
    public void A_stress_result_or_an_offline_run_has_nothing_to_be_pleased_by() => Assert.False(ReviewPolicy.Pleased(VerdictState.None, null, null));

    [Fact]
    public void Never_asks_when_pleased_but_not_verified() => Assert.False(Ask(pleased: true, verified: false));

    [Fact]
    public void Never_asks_when_everything_else_is_fine_but_nobody_is_pleased() => Assert.False(Ask(pleased: false));

    [Fact]
    public void Asks_when_pleased_and_never_asked_before() => Assert.True(Ask(pleased: true));

    [Fact]
    public void Does_not_ask_again_ten_days_after_an_ask() => Assert.False(Ask(daysAgo: 10, asks: 1, pleased: true));

    [Fact]
    public void Asks_again_121_days_after_the_first_ask() => Assert.True(Ask(daysAgo: 121, asks: 1, pleased: true));

    [Fact]
    public void Does_not_ask_a_fourth_time_even_when_pleased() => Assert.False(Ask(daysAgo: 400, asks: 3, pleased: true));

    // ── the server's "Faster than N%" line ──

    [Fact]
    public void Reads_the_percentage_of_the_servers_line()
    {
        Assert.Equal(82, ReviewPolicy.FasterThanPercent([Line("Faster than 82% of PCs tested")]));
        Assert.Equal(50, ReviewPolicy.FasterThanPercent([Line("Faster than 50% of Windows PCs tested", "platform")]));
    }

    [Fact]
    public void Takes_the_highest_of_several_lines()
    {
        Assert.Equal(91, ReviewPolicy.FasterThanPercent([Line("Faster than 66% of Windows PCs tested", "platform"), Line("Faster than 91% of devices tested")]));
    }

    [Fact]
    public void Lines_without_a_percentage_say_nothing()
    {
        Assert.Null(ReviewPolicy.FasterThanPercent([Line("Faster than most PCs tested"), Line("The fastest Dell PC tested", "group"),
            Line("Faster than the Mac (M4)", "giant"), Line("The first Surface Laptop 7 on the leaderboard", "first")]));
        Assert.Null(ReviewPolicy.FasterThanPercent([]));
        Assert.Null(ReviewPolicy.FasterThanPercent(null));
    }

    [Fact]
    public void A_sections_line_does_not_count_for_the_run_as_a_whole()
    {
        Assert.Null(ReviewPolicy.FasterThanPercent([Line("Faster than 90% of PCs tested in graphics", "section")]));
        Assert.Equal(60, ReviewPolicy.FasterThanPercent([Line("Faster than 90% of PCs tested in graphics", "section"), Line("Faster than 60% of PCs tested")]));
    }

    [Fact]
    public void A_percentage_over_100_is_not_a_percentage()
    {
        Assert.Null(ReviewPolicy.FasterThanPercent([Line("Faster than 150% of PCs tested")]));
    }

    [Fact]
    public void The_servers_line_decides_by_the_threshold()
    {
        Assert.True(ReviewPolicy.Pleased(VerdictState.Below, ReviewPolicy.FasterThanPercent([Line("Faster than 50% of PCs tested")]), null));
        Assert.False(ReviewPolicy.Pleased(VerdictState.Below, ReviewPolicy.FasterThanPercent([Line("Faster than 49% of PCs tested")]), null));
        Assert.Equal(50, ReviewPolicy.PleasedPercent);
    }
}
