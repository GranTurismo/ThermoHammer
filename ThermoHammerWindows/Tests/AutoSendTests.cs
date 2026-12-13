using System.Text.Json;
using ThermoHammer.Engine;

namespace ThermoHammer.Tests;

/// <summary>Auto-send: on for every PC until My PC's switch is turned off; when a finished run is sent or left alone, what is kept, and the words.</summary>
public class AutoSendTests
{
    private static AutoSendAction Decide(AutoSendState state, bool eligible = true, bool alreadySent = false, bool release = true) =>
        AutoSend.Decide(state, eligible, alreadySent, release);

    // ── the rule: no question, on by default, only an explicit off keeps a run away ──

    [Fact]
    public void A_pc_that_never_touched_the_switch_sends() => Assert.Equal(AutoSendAction.Send, Decide(AutoSendState.Unset));

    [Fact]
    public void Sends_when_the_switch_was_turned_on() => Assert.Equal(AutoSendAction.Send, Decide(AutoSendState.On));

    [Fact]
    public void Leaves_it_to_the_button_when_the_switch_was_turned_off() => Assert.Equal(AutoSendAction.None, Decide(AutoSendState.Off));

    [Fact]
    public void There_is_no_question_only_send_or_nothing() =>
        Assert.Equal(new[] { "None", "Send" }, Enum.GetNames<AutoSendAction>().Order().ToArray());

    [Theory]
    [InlineData(AutoSendState.Unset, true)]
    [InlineData(AutoSendState.On, true)]
    [InlineData(AutoSendState.Off, false)]
    public void The_switch_in_My_PC_shows_on_unless_it_was_turned_off(AutoSendState state, bool shownOn) => Assert.Equal(shownOn, AutoSend.IsOn(state));

    [Theory]
    [InlineData(AutoSendState.Unset)]
    [InlineData(AutoSendState.On)]
    [InlineData(AutoSendState.Off)]
    public void Never_for_a_run_that_cannot_be_sent(AutoSendState state) => Assert.Equal(AutoSendAction.None, Decide(state, eligible: false));

    [Theory]
    [InlineData(AutoSendState.Unset)]
    [InlineData(AutoSendState.On)]
    [InlineData(AutoSendState.Off)]
    public void Never_twice_for_the_same_run(AutoSendState state) => Assert.Equal(AutoSendAction.None, Decide(state, alreadySent: true));

    [Theory]
    [InlineData(AutoSendState.Unset)]
    [InlineData(AutoSendState.On)]
    [InlineData(AutoSendState.Off)]
    public void Never_in_a_debug_build(AutoSendState state) => Assert.Equal(AutoSendAction.None, Decide(state, release: false));

    /// <summary>All 24 combinations against the rule written out once more: only an eligible, unsent run of a release build is sent, and not when the switch is off.</summary>
    [Fact]
    public void The_whole_table()
    {
        foreach (var state in Enum.GetValues<AutoSendState>())
            foreach (bool eligible in new[] { false, true })
                foreach (bool sent in new[] { false, true })
                    foreach (bool release in new[] { false, true })
                    {
                        var expected = release && eligible && !sent && state != AutoSendState.Off ? AutoSendAction.Send : AutoSendAction.None;
                        Assert.True(expected == Decide(state, eligible, sent, release), $"{state} eligible={eligible} sent={sent} release={release}");
                    }
    }

    [Fact]
    public void The_debug_configuration_is_what_turns_it_off()
    {
#if DEBUG
        Assert.False(AutoSend.ReleaseBuild);
        Assert.Equal(AutoSendAction.None, AutoSend.Decide(AutoSendState.Unset, true, false, AutoSend.ReleaseBuild));
        Assert.Equal(AutoSendAction.None, AutoSend.Decide(AutoSendState.On, true, false, AutoSend.ReleaseBuild));
#else
        Assert.True(AutoSend.ReleaseBuild);
        Assert.Equal(AutoSendAction.Send, AutoSend.Decide(AutoSendState.Unset, true, false, AutoSend.ReleaseBuild));
        Assert.Equal(AutoSendAction.Send, AutoSend.Decide(AutoSendState.On, true, false, AutoSend.ReleaseBuild));
#endif
    }

    // ── what is kept (settings.json "autoSend": "on" / "off", absent = never touched = on) ──

    [Fact]
    public void A_missing_value_is_unset_and_sends()
    {
        Assert.Equal(AutoSendState.Unset, AutoSend.Parse(null));
        Assert.Equal(AutoSendState.Unset, AutoSend.Parse(""));
        Assert.Equal(AutoSendAction.Send, Decide(AutoSend.Parse(null)));
    }

    [Fact]
    public void Garbage_is_the_default_so_it_sends_and_the_switch_shows_on()
    {
        foreach (var garbage in new[] { "maybe", "true", "0", "no", "of f" })
        {
            Assert.Equal(AutoSendState.Unset, AutoSend.Parse(garbage));
            Assert.Equal(AutoSendAction.Send, Decide(AutoSend.Parse(garbage)));
            Assert.True(AutoSend.IsOn(AutoSend.Parse(garbage)));
        }
    }

    [Fact]
    public void The_words_are_read_whatever_their_case_or_spaces()
    {
        Assert.Equal(AutoSendState.On, AutoSend.Parse(" ON "));
        Assert.Equal(AutoSendState.Off, AutoSend.Parse("Off"));
        Assert.Equal(AutoSendState.Off, AutoSend.Parse("  off\n"));
    }

    [Theory]
    [InlineData(AutoSendState.Unset)]
    [InlineData(AutoSendState.On)]
    [InlineData(AutoSendState.Off)]
    public void Each_state_survives_the_settings_file(AutoSendState state)
    {
        // as Settings.Set / Settings.String do it: a string value in the JSON object, the key removed for null
        var file = new Dictionary<string, JsonElement>();
        if (AutoSend.Store(state) is { } value) file[AutoSend.Key] = JsonSerializer.SerializeToElement(value);
        var read = JsonSerializer.Deserialize<Dictionary<string, JsonElement>>(JsonSerializer.Serialize(file))!;
        string? back = read.TryGetValue(AutoSend.Key, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;
        Assert.Equal(state, AutoSend.Parse(back));
    }

    [Fact]
    public void A_stored_value_that_is_not_a_string_reads_as_unset_and_sends()
    {
        // Settings.String gives null for a number or a boolean under the key
        var read = JsonSerializer.Deserialize<Dictionary<string, JsonElement>>("""{"autoSend": true}""")!;
        string? back = read.TryGetValue(AutoSend.Key, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;
        Assert.Equal(AutoSendState.Unset, AutoSend.Parse(back));
        Assert.Equal(AutoSendAction.Send, Decide(AutoSend.Parse(back)));
    }

    [Fact]
    public void An_unset_stores_nothing_and_the_others_a_word()
    {
        Assert.Null(AutoSend.Store(AutoSendState.Unset));
        Assert.Equal("on", AutoSend.Store(AutoSendState.On));
        Assert.Equal("off", AutoSend.Store(AutoSendState.Off));
        Assert.Equal("autoSend", AutoSend.Key);
    }

    [Fact]
    public void Toggling_the_switch_writes_an_explicit_value_that_comes_back()
    {
        // what the switch in My PC stores: turning an unset PC off keeps "off", turning it back on keeps "on" (never null)
        Assert.Equal(AutoSendState.Off, AutoSend.Parse(AutoSend.Store(AutoSendState.Off)));
        Assert.Equal(AutoSendState.On, AutoSend.Parse(AutoSend.Store(AutoSendState.On)));
        Assert.False(AutoSend.IsOn(AutoSend.Parse(AutoSend.Store(AutoSendState.Off))));
        Assert.True(AutoSend.IsOn(AutoSend.Parse(AutoSend.Store(AutoSendState.On))));
        Assert.Equal(AutoSendAction.None, Decide(AutoSend.Parse(AutoSend.Store(AutoSendState.Off))));
    }

    // ── the words ──

    [Fact]
    public void The_switch_in_My_PC_has_its_label_and_helper_line()
    {
        Assert.Equal(ShareLinks.Device, "PC");
        Assert.Equal("Share results with the rankings", AutoSend.SettingLabel);   // the simpler design's wording (was "Add my results to the rankings automatically")
        Assert.Equal("Your PC's model, specs and scores. No name or account.", AutoSend.SettingHelp());
        Assert.Equal("Results stay on this PC.", AutoSend.SettingHelpOff());
        Assert.Equal("Results stay on this Mac.", AutoSend.SettingHelpOff("Mac"));
        Assert.Equal("Your Mac's model, specs and scores. No name or account.", AutoSend.SettingHelp("Mac"));
    }
}
