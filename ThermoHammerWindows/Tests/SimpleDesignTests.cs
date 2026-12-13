using ThermoHammer.Engine;

namespace ThermoHammer.Tests;

/// <summary>The "simpler, clearer" design's words and numbers: Home's status line, the running screen, the result's bar and status row,
/// the heat result, the rankings' short list and My PC's sparkline — all pure, so they are checked here instead of on a screen.</summary>
public class SimpleDesignTests
{
    // ── Home's status line ──

    [Fact]
    public void Home_status_is_ready_when_cool_and_plugged_in()
    {
        var s = HomeStatus.Of(ThermalLevel.Nominal, 29.4, hasBattery: true, onAc: true, 80, batterySaver: false, lowPower: false);
        Assert.True(s.Fine);
        Assert.Equal("Ready to test: cool (29 °C) and plugged in", s.Text);
    }

    [Fact]
    public void Home_status_for_a_desktop_does_not_ask_to_plug_in_and_skips_a_missing_temperature()
    {
        Assert.Equal("Ready to test: cool", HomeStatus.Of(ThermalLevel.Nominal, null, false, true, null, false, false).Text);
        Assert.Equal("Ready to test: cool (45 °C)", HomeStatus.Of(ThermalLevel.Nominal, 45, false, true, null, false, false).Text);
    }

    [Fact]
    public void Home_status_names_the_first_thing_to_fix_and_is_amber()
    {
        var saver = HomeStatus.Of(ThermalLevel.Serious, 80, true, false, 10, batterySaver: true, lowPower: true);
        Assert.False(saver.Fine);
        Assert.StartsWith("Battery saver is on", saver.Text);
        Assert.StartsWith("Best power efficiency is on", HomeStatus.Of(ThermalLevel.Nominal, null, false, true, null, batterySaver: false, lowPower: true).Text);
        Assert.Equal("Battery at 12%. Plug in before you start.", HomeStatus.Of(ThermalLevel.Nominal, null, true, false, 12, false, false).Text);
        Assert.Equal("On battery. Plug in for a full-speed result.", HomeStatus.Of(ThermalLevel.Nominal, null, true, false, 64, false, false).Text);
        var hot = HomeStatus.Of(ThermalLevel.Fair, 71.2, true, true, 90, false, false);
        Assert.False(hot.Fine);
        Assert.Equal("Warm right now (71 °C). The test waits for it to cool first.", hot.Text);
        Assert.StartsWith("Very hot right now.", HomeStatus.Of(ThermalLevel.Critical, null, false, true, null, false, false).Text);
    }

    // ── the running screen ──

    [Theory]
    [InlineData(0, 100, 0)]
    [InlineData(62, 100, 62)]
    [InlineData(99.9, 100, 99)]
    [InlineData(100, 100, 100)]
    [InlineData(250, 100, 100)]
    [InlineData(10, 0, 0)]
    public void Percent_is_whole_and_never_over_100(double done, double total, int expected) => Assert.Equal(expected, RunProgress.Percent(done, total));

    [Theory]
    [InlineData(0, "Almost done")]
    [InlineData(-5, "Almost done")]
    [InlineData(30, "Less than a minute left")]
    [InlineData(44.9, "Less than a minute left")]
    [InlineData(45, "About 1 min left")]
    [InlineData(89, "About 1 min left")]
    [InlineData(90, "About 2 min left")]
    [InlineData(200, "About 3 min left")]
    [InlineData(600, "About 10 min left")]
    public void Time_left_is_in_whole_minutes(double seconds, string expected) => Assert.Equal(expected, RunProgress.TimeLeft(seconds));

    [Fact]
    public void Steps_follow_the_order_windows_runs_and_use_the_designs_words()
    {
        var rows = RunSteps.Build([1, 1, 0.4, 0, 0], current: 2, preparing: false);
        Assert.Equal(["Processor", "Memory", "Graphics", "Smoothness", "AI features"], rows.Select(r => r.Name));
        Assert.Equal([StepState.Done, StepState.Done, StepState.Now, StepState.Next, StepState.Waiting], rows.Select(r => r.State));
        Assert.Equal(["Done", "Done", "Testing now", "Next", "Waiting"], rows.Select(r => r.Word));
    }

    [Fact]
    public void Steps_between_two_tests_keep_the_part_done_section_as_now()
    {
        var rows = RunSteps.Build([1, 0.5, 0, 0, 0], current: -1, preparing: false);
        Assert.Equal([StepState.Done, StepState.Now, StepState.Next, StepState.Waiting, StepState.Waiting], rows.Select(r => r.State));
    }

    [Fact]
    public void Steps_while_the_pc_is_cooling_have_nothing_testing_and_the_first_one_next()
    {
        var rows = RunSteps.Build([0, 0, 0, 0, 0], current: -1, preparing: true);
        Assert.Equal([StepState.Next, StepState.Waiting, StepState.Waiting, StepState.Waiting, StepState.Waiting], rows.Select(r => r.State));
    }

    [Fact]
    public void Steps_after_a_finished_section_with_a_pause_name_the_one_after_it_next()
    {
        var rows = RunSteps.Build([1, 1, 1, 0, 0], current: -1, preparing: false);
        Assert.Equal([StepState.Done, StepState.Done, StepState.Done, StepState.Next, StepState.Waiting], rows.Select(r => r.State));
    }

    [Fact]
    public void Steps_show_only_the_sections_the_run_has()
    {
        bool[] planned = RunSteps.Planned([0, 0, 40, 60, 30]);
        Assert.Equal([false, false, true, true, true], planned);
        var rows = RunSteps.Build([0, 0, 0.5, 0, 0], current: 2, preparing: false, planned);
        Assert.Equal(["Graphics", "Smoothness", "AI features"], rows.Select(r => r.Name));
        Assert.Equal([StepState.Now, StepState.Next, StepState.Waiting], rows.Select(r => r.State));
    }

    [Fact]
    public void Everything_done_has_no_next_step()
    {
        var rows = RunSteps.Build([1, 1, 1, 1, 1], current: -1, preparing: false);
        Assert.All(rows, r => Assert.Equal(StepState.Done, r.State));
    }

    [Theory]
    [InlineData(ThermalLevel.Nominal, "fine")]
    [InlineData(ThermalLevel.Fair, "warm")]
    [InlineData(ThermalLevel.Serious, "hot")]
    [InlineData(ThermalLevel.Critical, "very hot")]
    public void Heat_word_for_the_temperature_tile(ThermalLevel level, string word) => Assert.Equal(word, RunHeat.Word(level));

    // ── the result: the Slower · Typical · Faster bar ──

    private static readonly VerdictStats Twenty = new(Runs: 20, Median: 14410, P25: 13900, P75: 15300, Best: 16800);

    [Fact]
    public void Gauge_puts_the_quartiles_at_their_marks()
    {
        Assert.Equal(0.25, ResultGauge.Position(13900, Twenty, band: true), 6);
        Assert.Equal(0.50, ResultGauge.Position(14410, Twenty, band: true), 6);
        Assert.Equal(0.75, ResultGauge.Position(15300, Twenty, band: true), 6);
        Assert.Equal(1.0, ResultGauge.Position(16800, Twenty, band: true), 6);
    }

    [Fact]
    public void Gauge_runs_between_the_marks_and_stops_at_both_ends()
    {
        double between = ResultGauge.Position(14000, Twenty, band: true);
        Assert.InRange(between, 0.25, 0.5);
        Assert.Equal(0, ResultGauge.Position(1000, Twenty, band: true));
        Assert.Equal(1, ResultGauge.Position(30000, Twenty, band: true));
        Assert.Equal(0, ResultGauge.Position(0, Twenty, band: true));
    }

    [Fact]
    public void Gauge_never_goes_backwards_as_the_score_rises()
    {
        double last = -1;
        for (int total = 5000; total <= 20000; total += 250)
        {
            double p = ResultGauge.Position(total, Twenty, band: true);
            Assert.True(p >= last, $"{total}: {p} < {last}");
            last = p;
        }
    }

    [Fact]
    public void Gauge_with_only_a_median_puts_it_in_the_middle()
    {
        var few = new VerdictStats(Runs: 3, Median: 12000, P25: 0, P75: 0, Best: 13000);
        Assert.Equal(0.5, ResultGauge.Position(12000, few, band: false), 6);
        Assert.True(ResultGauge.Position(12500, few, band: false) > 0.5);
        Assert.True(ResultGauge.Position(9000, few, band: false) < 0.5);
        Assert.Equal(1, ResultGauge.Position(13000, few, band: false), 6);
    }

    [Fact]
    public void Gauge_copes_with_quartiles_that_are_all_the_same()
    {
        var flat = new VerdictStats(Runs: 9, Median: 10000, P25: 10000, P75: 10000, Best: 10000);
        double p = ResultGauge.Position(10000, flat, band: true);
        Assert.InRange(p, 0, 1);
        Assert.True(ResultGauge.Position(9000, flat, band: true) <= p);
        Assert.True(ResultGauge.Position(11000, flat, band: true) >= p);
    }

    // ── "Faster than 64%" ──

    [Fact]
    public void Faster_than_line_is_cut_around_its_number()
    {
        var line = FasterThanLine.Parse("Faster than 64% of Galaxy A55 phones");
        Assert.NotNull(line);
        Assert.Equal("Faster than ", line!.Before);
        Assert.Equal("64%", line.Percent);
        Assert.Equal(" of Galaxy A55 phones", line.After);
        Assert.Equal(64, line.Value);
        Assert.Equal("Faster than 64% of Galaxy A55 phones", line.Text);
    }

    [Theory]
    [InlineData("Faster than most PCs tested")]
    [InlineData("The 3rd fastest PC tested")]
    [InlineData("Faster than the Surface Pro 9")]
    [InlineData("Faster than 1234% of PCs")]
    [InlineData("Not faster than 80% of anything")]
    [InlineData("")]
    [InlineData(null)]
    public void Other_lines_are_not_a_percentage(string? text) => Assert.Null(FasterThanLine.Parse(text));

    [Fact]
    public void Pick_takes_the_highest_line_about_the_whole_run_and_skips_sections()
    {
        var line = FasterThanLine.Pick(
        [
            new Highlight("The 3rd fastest PC tested", "", "rank"),
            new Highlight("Faster than 61% of PCs tested", "", "overall"),
            new Highlight("Faster than 97% of PCs tested in storage speed", "", "section"),
            new Highlight("Faster than 88% of Dell PCs tested", "", "group"),
        ]);
        Assert.Equal("Faster than 88% of Dell PCs tested", line!.Text);
        Assert.Null(FasterThanLine.Pick(null));
        Assert.Null(FasterThanLine.Pick([new Highlight("Faster than 90% of PCs tested in graphics", "", "section")]));
    }

    // ── the result's words ──

    [Fact]
    public void Result_pill_uses_plain_words_and_the_verdicts_own_for_the_first_runs()
    {
        Assert.Equal("Running great", ResultWords.Pill(VerdictState.Fastest, "Among the fastest of this model"));
        Assert.Equal("Running normally", ResultWords.Pill(VerdictState.Normal, "Normal for this model"));
        Assert.Equal("Slower than usual", ResultWords.Pill(VerdictState.Below, "Below typical for this model"));
        Assert.Equal("No others of this model yet", ResultWords.Pill(VerdictState.First, "No others of this model yet"));
        Assert.Equal("3 other runs of this model", ResultWords.Pill(VerdictState.Few, "3 other runs of this model"));
        Assert.Null(ResultWords.Pill(VerdictState.None, null));
    }

    [Fact]
    public void Result_headline_and_sentence_never_say_median_or_verified()
    {
        foreach (var state in Enum.GetValues<VerdictState>())
        {
            string text = ResultWords.Headline(state, 14000, 14410, "ThinkPad X1", 28, counted: true) + " " + ResultWords.Sentence(state, "PC", "ThinkPad X1", 6, counted: true);
            Assert.DoesNotContain("median", text, StringComparison.OrdinalIgnoreCase);
            Assert.DoesNotContain("verified", text, StringComparison.OrdinalIgnoreCase);
            Assert.DoesNotContain("percentile", text, StringComparison.OrdinalIgnoreCase);
        }
    }

    [Fact]
    public void Result_headline_by_state()
    {
        Assert.Equal("Faster than most ThinkPad X1s", ResultWords.Headline(VerdictState.Fastest, 16000, 14410, "ThinkPad X1", null, true));
        Assert.Equal("Faster than a typical ThinkPad X1", ResultWords.Headline(VerdictState.Normal, 14500, 14410, "ThinkPad X1", null, true));
        Assert.Equal("Close to a typical ThinkPad X1", ResultWords.Headline(VerdictState.Normal, 14000, 14410, "ThinkPad X1", null, true));
        Assert.Equal("Close to a typical ThinkPad X1", ResultWords.Headline(VerdictState.Few, 14000, 14410, "ThinkPad X1", null, true));
        Assert.Equal("Your ThinkPad X1 can do about 28% better", ResultWords.Headline(VerdictState.Below, 11240, 14410, "ThinkPad X1", 28, true));
        Assert.Equal("The first ThinkPad X1 in the rankings", ResultWords.Headline(VerdictState.First, 14000, 0, "ThinkPad X1", null, true));
        Assert.Equal("No other ThinkPad X1 tested yet", ResultWords.Headline(VerdictState.First, 14000, 0, "ThinkPad X1", null, false));
        Assert.Equal("", ResultWords.Headline(VerdictState.None, 14000, 0, "ThinkPad X1", null, false));
    }

    [Fact]
    public void Result_sentence_by_state()
    {
        Assert.Equal("Nothing is wrong. Your PC scores like most ThinkPad X1s.", ResultWords.Sentence(VerdictState.Normal, "PC", "ThinkPad X1", 20, true));
        Assert.Equal("Nothing is wrong. Your PC scores higher than most ThinkPad X1s.", ResultWords.Sentence(VerdictState.Fastest, "PC", "ThinkPad X1", 20, true));
        Assert.StartsWith("Your PC scores below most ThinkPad X1s.", ResultWords.Sentence(VerdictState.Below, "PC", "ThinkPad X1", 20, true));
        Assert.Equal("Only 1 other ThinkPad X1 tested so far, so this comparison is rough.", ResultWords.Sentence(VerdictState.Few, "PC", "ThinkPad X1", 1, true));
        Assert.Equal("Only 3 other ThinkPad X1s tested so far, so this comparison is rough.", ResultWords.Sentence(VerdictState.Few, "PC", "ThinkPad X1", 3, true));
        Assert.Equal("Compare with other ThinkPad X1s when you're online.", ResultWords.Sentence(VerdictState.None, "PC", "ThinkPad X1", 0, false));
    }

    [Fact]
    public void Result_conditions_line_is_only_for_normal_runs()
    {
        Assert.Equal("Tested in normal conditions · Windows 11", ResultWords.Conditions(true, "Windows 11"));
        Assert.Equal("Tested in normal conditions", ResultWords.Conditions(true, null));
        Assert.Equal("", ResultWords.Conditions(false, "Windows 11"));
    }

    // ── the status row ──

    [Fact]
    public void Status_row_states()
    {
        // sent
        var sent = ResultStatus.Of(submitted: true, submitting: false, failed: false, complete: true, verified: true, online: true, autoSends: true);
        Assert.Equal((RankState.Sent, "Added to the rankings", "Change"), (sent.State, sent.Text, sent.Action));
        Assert.True(sent.Good);
        // sending
        var sending = ResultStatus.Of(false, true, false, true, true, true, true);
        Assert.Equal((RankState.Sending, "Adding to the rankings…", null), (sending.State, sending.Text, sending.Action));
        // offline with auto-send on: it will go by itself
        var waiting = ResultStatus.Of(false, false, false, true, true, online: false, autoSends: true);
        Assert.Equal((RankState.WaitingOnline, "Will be added when you are online"), (waiting.State, waiting.Text));
        // auto-send off (or an earlier run): the button that sends this one run
        var off = ResultStatus.Of(false, false, false, true, true, online: true, autoSends: false);
        Assert.Equal((RankState.NotSent, "Not in the rankings", "Add it"), (off.State, off.Text, off.Action));
        // a failed send
        var failed = ResultStatus.Of(false, false, failed: true, true, true, true, true);
        Assert.Equal((RankState.Failed, "Try again"), (failed.State, failed.Action));
    }

    [Fact]
    public void Status_row_for_a_run_the_rankings_do_not_take_has_no_button()
    {
        var unverified = ResultStatus.Of(false, false, false, complete: true, verified: false, online: true, autoSends: true);
        Assert.Equal(RankState.NotRanked, unverified.State);
        Assert.Null(unverified.Action);
        Assert.Contains("verified", unverified.Text);
        var partial = ResultStatus.Of(false, false, false, complete: false, verified: true, online: true, autoSends: true);
        Assert.Equal(RankState.NotRanked, partial.State);
        Assert.Contains("every test", partial.Text);
        // a run that is on the board stays sent whatever else is true
        Assert.Equal(RankState.Sent, ResultStatus.Of(true, true, true, false, false, false, false).State);
    }

    // ── the heat result ──

    [Theory]
    [InlineData(100, HeatVerdict.HoldsUp)]
    [InlineData(90, HeatVerdict.HoldsUp)]
    [InlineData(89.9, HeatVerdict.SlowsALittle)]
    [InlineData(75, HeatVerdict.SlowsALittle)]
    [InlineData(74.9, HeatVerdict.SlowsALot)]
    [InlineData(10, HeatVerdict.SlowsALot)]
    public void Heat_verdict_thresholds(double kept, HeatVerdict expected) => Assert.Equal(expected, HeatWords.Verdict(kept));

    [Fact]
    public void Heat_verdict_line_is_the_one_the_slowdown_marker_uses()
    {
        Assert.Equal(StressSlowdown.Threshold * 100, HeatWords.HoldsUpAt);
        Assert.Equal(["Holds up well", "Slows a little", "Slows a lot"], new[] { HeatVerdict.HoldsUp, HeatVerdict.SlowsALittle, HeatVerdict.SlowsALot }.Select(HeatWords.Pill));
    }

    [Fact]
    public void Heat_kept_line_and_labels()
    {
        Assert.Equal("of its speed kept after 20 minutes at full power", HeatWords.KeptLine(20, true));
        Assert.Equal("of its speed kept after 1 minute on one core", HeatWords.KeptLine(1, false));
        Assert.Equal("40 s", HeatWords.Minutes(40));
        Assert.Equal("8 min", HeatWords.Minutes(480));
        Assert.Equal("7 min", HeatWords.Minutes(400));
        Assert.Equal(["Cool", "Warm", "Hot", "Very hot"], new[] { ThermalLevel.Nominal, ThermalLevel.Fair, ThermalLevel.Serious, ThermalLevel.Critical }.Select(HeatWords.Hottest));
    }

    [Theory]
    [InlineData(100, 80)]
    [InlineData(92, 80)]
    [InlineData(80, 80)]
    [InlineData(79.9, 60)]
    [InlineData(61, 60)]
    [InlineData(59, 40)]
    [InlineData(3, 0)]
    [InlineData(-4, 0)]
    public void Heat_chart_axis_low(double lowest, int expected) => Assert.Equal(expected, HeatChartMath.AxisLow(lowest));

    [Fact]
    public void Heat_chart_gridlines_are_100_90_80_like_the_design()
    {
        Assert.Equal([100, 90, 80], HeatChartMath.Gridlines(91));
        Assert.Equal([100, 80, 60], HeatChartMath.Gridlines(70));
        Assert.Equal([100, 50, 0], HeatChartMath.Gridlines(10));
    }

    [Fact]
    public void Heat_chart_places_samples()
    {
        // the plot is 40…300 wide and 10…130 high, 100 % at the top, the axis low at the bottom
        Assert.Equal(10, HeatChartMath.Y(100, 80, 10, 130), 6);
        Assert.Equal(70, HeatChartMath.Y(90, 80, 10, 130), 6);
        Assert.Equal(130, HeatChartMath.Y(80, 80, 10, 130), 6);
        Assert.Equal(10, HeatChartMath.Y(104, 80, 10, 130), 6);    // above 100 is held at the top
        Assert.Equal(130, HeatChartMath.Y(40, 80, 10, 130), 6);    // below the axis is held at the bottom
        Assert.Equal(40, HeatChartMath.X(0, 1200, 40, 300), 6);
        Assert.Equal(170, HeatChartMath.X(600, 1200, 40, 300), 6);
        Assert.Equal(300, HeatChartMath.X(1500, 1200, 40, 300), 6);
        Assert.Equal(40, HeatChartMath.X(10, 0, 40, 300), 6);
    }

    [Fact]
    public void Heat_chart_splits_the_curve_at_the_slowdown_into_mint_then_ember()
    {
        (double, double)[] curve = [(0, 100), (240, 100), (480, 99), (720, 95), (1200, 91)];
        var (mint, ember) = HeatChartMath.Split(curve, 480);
        Assert.Equal([(0.0, 100.0), (240.0, 100.0), (480.0, 99.0)], mint);
        Assert.Equal([(480.0, 99.0), (720.0, 95.0), (1200.0, 91.0)], ember);   // shares the last mint sample: one whole line
    }

    [Fact]
    public void Heat_chart_without_a_slowdown_is_all_mint()
    {
        (double, double)[] curve = [(0, 100), (300, 98)];
        var none = HeatChartMath.Split(curve, null);
        Assert.Equal(2, none.Mint.Count);
        Assert.Empty(none.Ember);
        var late = HeatChartMath.Split(curve, 900);
        Assert.Equal(2, late.Mint.Count);
        Assert.Empty(late.Ember);
        Assert.Empty(HeatChartMath.Split([], 60).Mint);
    }

    // ── the rankings ──

    [Theory]
    [InlineData(14, 86, 16)]
    [InlineData(1, 86, 1)]
    [InlineData(86, 86, 100)]
    [InlineData(1, 1000, 1)]
    [InlineData(5, 0, 100)]
    public void Top_percent_is_the_places_share_rounded_and_at_least_one(int rank, int total, int expected) =>
        Assert.Equal(expected, RankingWindow.TopPercent(rank, total));

    [Fact]
    public void Short_list_far_down_has_the_top_a_gap_and_the_own_row_with_the_next()
    {
        var items = RankingWindow.Build(86, own: 13);   // rank 14
        Assert.Equal([0, 1, 2, 3, 13, 14], items.Select(i => i.Index));
        Assert.Equal([false, false, false, false, true, false], items.Select(i => i.GapBefore));
    }

    [Fact]
    public void Short_list_near_the_top_runs_straight_through_without_a_gap()
    {
        var items = RankingWindow.Build(86, own: 2);
        Assert.Equal([0, 1, 2, 3], items.Select(i => i.Index));
        Assert.DoesNotContain(items, i => i.GapBefore);
        var edge = RankingWindow.Build(86, own: 4);   // rank 5 sits right under the top four
        Assert.Equal([0, 1, 2, 3, 4, 5], edge.Select(i => i.Index));
        Assert.DoesNotContain(edge, i => i.GapBefore);
        var gap = RankingWindow.Build(86, own: 6);
        Assert.Equal([0, 1, 2, 3, 6, 7], gap.Select(i => i.Index));
        Assert.Single(gap, i => i.GapBefore);
    }

    [Fact]
    public void Short_list_for_the_last_place_shows_the_one_above_it()
    {
        var items = RankingWindow.Build(30, own: 29);
        Assert.Equal([0, 1, 2, 3, 28, 29], items.Select(i => i.Index));
        Assert.Equal(28, items.Single(i => i.GapBefore).Index);
    }

    [Fact]
    public void Short_list_without_an_own_row_is_just_the_top_and_handles_tiny_boards()
    {
        Assert.Equal([0, 1, 2, 3, 4, 5], RankingWindow.Build(86, null).Select(i => i.Index));
        Assert.Equal([0, 1], RankingWindow.Build(2, null).Select(i => i.Index));
        Assert.Equal([0], RankingWindow.Build(1, own: 0).Select(i => i.Index));
        Assert.Empty(RankingWindow.Build(0, null));
        Assert.Equal([0, 1, 2, 3, 4, 5], RankingWindow.Build(86, own: 999).Select(i => i.Index));   // not on the board
    }

    [Fact]
    public void Row_bars()
    {
        Assert.Equal(0.5, RankingWindow.Bar(500, 1000));
        Assert.Equal(1, RankingWindow.Bar(2000, 1000));
        Assert.Equal(0, RankingWindow.Bar(5, 0));
        Assert.Equal(0.55, RankingWindow.KeptBar(91), 6);
        Assert.Equal(0, RankingWindow.KeptBar(60));
        Assert.Equal(1, RankingWindow.KeptBar(100));
    }

    // ── My PC's sparkline ──

    [Fact]
    public void Sparkline_spaces_runs_evenly_and_puts_higher_scores_higher_up()
    {
        var pts = ScoresSpark.Points([13200, 14000, 14820], left: 8, right: 310, top: 10, bottom: 58);
        Assert.Equal(3, pts.Count);
        Assert.Equal(8, pts[0].x, 6);
        Assert.Equal(159, pts[1].x, 6);
        Assert.Equal(310, pts[2].x, 6);
        Assert.True(pts[0].y > pts[1].y && pts[1].y > pts[2].y);      // y grows downward
        Assert.All(pts, p => Assert.InRange(p.y, 10, 58));
    }

    [Fact]
    public void Sparkline_with_one_run_is_a_dot_in_the_middle_and_equal_runs_stay_inside()
    {
        var one = ScoresSpark.Points([14820], 8, 310, 10, 58);
        Assert.Equal(159, one[0].x, 6);
        Assert.InRange(one[0].y, 10, 58);
        var same = ScoresSpark.Points([9000, 9000, 9000], 0, 100, 0, 40);
        Assert.All(same, p => Assert.InRange(p.y, 0, 40));
        Assert.Empty(ScoresSpark.Points([], 0, 100, 0, 40));
    }

    [Fact]
    public void Sparkline_months_label_the_first_run_of_each_month_and_cap_the_count()
    {
        var dates = new[] { new DateTime(2026, 10, 3), new DateTime(2026, 10, 20), new DateTime(2026, 11, 26), new DateTime(2026, 12, 10) };
        Assert.Equal([(0, "Oct"), (2, "Nov"), (3, "Dec")], ScoresSpark.Months(dates));
        var many = Enumerable.Range(0, 10).Select(i => new DateTime(2026, 1, 1).AddMonths(i)).ToList();
        var capped = ScoresSpark.Months(many, 4);
        Assert.Equal(4, capped.Count);
        Assert.Equal((0, "Jan"), capped[0]);
        Assert.Equal((9, "Oct"), capped[^1]);
    }
}
