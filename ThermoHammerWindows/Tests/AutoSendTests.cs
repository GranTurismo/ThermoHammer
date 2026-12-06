using System.Text.Json;
using ThermoHammer.Engine;

namespace ThermoHammer.Tests;

/// <summary>Auto-send: when a finished run is asked about, sent or left alone, what is kept, and the words — the phones' rule and strings.</summary>
public class AutoSendTests
{
    private static AutoSendAction Decide(AutoSendState state, bool eligible = true, bool alreadySent = false, bool release = true) =>
        AutoSend.Decide(state, eligible, alreadySent, release);

    [Fact]
    public void Asks_once_when_the_user_has_not_answered() => Assert.Equal(AutoSendAction.Ask, Decide(AutoSendState.Unset));

    [Fact]
    public void Sends_when_the_user_agreed() => Assert.Equal(AutoSendAction.Send, Decide(AutoSendState.On));

    [Fact]
    public void Leaves_it_to_the_button_when_the_user_declined() => Assert.Equal(AutoSendAction.None, Decide(AutoSendState.Off));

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

    /// <summary>All 24 combinations against the rule written out once more: only an eligible, unsent run of a release build is ever asked about or sent.</summary>
    [Fact]
    public void The_whole_table()
    {
        foreach (var state in Enum.GetValues<AutoSendState>())
            foreach (bool eligible in new[] { false, true })
                foreach (bool sent in new[] { false, true })
                    foreach (bool release in new[] { false, true })
                    {
                        var expected = !release || !eligible || sent ? AutoSendAction.None
                            : state == AutoSendState.Unset ? AutoSendAction.Ask
                            : state == AutoSendState.On ? AutoSendAction.Send : AutoSendAction.None;
                        Assert.True(expected == Decide(state, eligible, sent, release), $"{state} eligible={eligible} sent={sent} release={release}");
                    }
    }

    [Fact]
    public void The_debug_configuration_is_what_turns_it_off()
    {
#if DEBUG
        Assert.False(AutoSend.ReleaseBuild);
        Assert.Equal(AutoSendAction.None, AutoSend.Decide(AutoSendState.On, true, false, AutoSend.ReleaseBuild));
#else
        Assert.True(AutoSend.ReleaseBuild);
        Assert.Equal(AutoSendAction.Send, AutoSend.Decide(AutoSendState.On, true, false, AutoSend.ReleaseBuild));
#endif
    }

    // ── what is kept (settings.json "autoSend": "on" / "off", absent = not answered) ──

    [Fact]
    public void A_missing_value_is_not_answered_yet()
    {
        Assert.Equal(AutoSendState.Unset, AutoSend.Parse(null));
        Assert.Equal(AutoSendState.Unset, AutoSend.Parse(""));
    }

    [Fact]
    public void Garbage_is_not_an_answer_so_the_app_asks_rather_than_sends()
    {
        Assert.Equal(AutoSendState.Unset, AutoSend.Parse("maybe"));
        Assert.Equal(AutoSendState.Unset, AutoSend.Parse("true"));
    }

    [Fact]
    public void The_words_are_read_whatever_their_case_or_spaces()
    {
        Assert.Equal(AutoSendState.On, AutoSend.Parse(" ON "));
        Assert.Equal(AutoSendState.Off, AutoSend.Parse("Off"));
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
    public void Unset_stores_nothing_and_the_others_a_word()
    {
        Assert.Null(AutoSend.Store(AutoSendState.Unset));
        Assert.Equal("on", AutoSend.Store(AutoSendState.On));
        Assert.Equal("off", AutoSend.Store(AutoSendState.Off));
        Assert.Equal("autoSend", AutoSend.Key);
    }

    // ── the words ──

    [Fact]
    public void The_question_says_what_is_sent_what_is_not_and_where_to_change_it()
    {
        Assert.Equal("Add your score to the public rankings?", AutoSend.AskTitle);
        Assert.Equal(
            "Your PC's model, its scores and the test numbers are added to the public rankings, so you can see how it compares. " +
            "No name, account or personal data is sent. Later runs are added automatically. You can change this any time in My PC.",
            AutoSend.AskBody());
        Assert.Equal("Add it", AutoSend.AddIt);
        Assert.Equal("Not now", AutoSend.NotNow);
    }

    [Fact]
    public void The_question_names_the_device_the_app_names_it()
    {
        Assert.Equal(ShareLinks.Device, "PC");
        Assert.Contains("My PC.", AutoSend.AskBody());
        Assert.Contains("Your Mac's model", AutoSend.AskBody("Mac"));
        Assert.EndsWith("any time in My Mac.", AutoSend.AskBody("Mac"));
    }

    [Fact]
    public void The_switch_in_My_PC_has_its_label_and_helper_line()
    {
        Assert.Equal("Add my results to the rankings automatically", AutoSend.SettingLabel);
        Assert.Equal("Your PC's model and scores. No name or account.", AutoSend.SettingHelp());
    }
}
