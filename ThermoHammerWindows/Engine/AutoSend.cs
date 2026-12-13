namespace ThermoHammer.Engine;

/// <summary>
/// What My PC's switch has said: [Unset] it was never touched (nothing stored, or something unreadable), [On] or [Off] it was set by hand.
/// An unset PC behaves as On: only an explicit Off keeps results off the rankings.
/// </summary>
public enum AutoSendState { Unset, On, Off }

/// <summary>What to do with a result that was just shown: send it, or leave it to the Add to rankings button.</summary>
public enum AutoSendAction { Send, None }

/// <summary>
/// AUTO-SEND — a finished benchmark goes to the public rankings without a click, and without a question: it is ON for every PC until
/// someone turns it off with the switch in My PC. Only about a quarter of the finished runs were ever sent by hand, so the rest never got
/// the server's "Faster than N%" line, a challenge link or a page on the website. The switch's value is kept in settings.json; only a
/// value written by the switch ("off") keeps a run away from the rankings. No Windows calls here (the tests run it on plain .NET);
/// what is sent is unchanged.
/// </summary>
public static class AutoSend
{
    /// <summary>settings.json's key: "on" or "off", written by My PC's switch; absent is <see cref="AutoSendState.Unset"/> (the switch was never touched: on).</summary>
    public const string Key = "autoSend";

    /// <summary>A debug build never sends by itself (a developer's run must not reach the live rankings).</summary>
    public static readonly bool ReleaseBuild =
#if DEBUG
        false;
#else
        true;
#endif

    /// <summary>
    /// Whether the switch counts as on: yes unless it was explicitly turned off. A PC that never touched it (<see cref="AutoSendState.Unset"/>)
    /// is on, and so is a stored value that cannot be read; this is what My PC's switch shows.
    /// </summary>
    public static bool IsOn(AutoSendState state) => state != AutoSendState.Off;

    /// <summary>
    /// [eligible]: the run can be sent today, which is what the Add to rankings button needs (verified, every section scored, online);
    /// [alreadySent]: it is on the board already or going there now, so it is never sent twice; [releaseBuild]: <see cref="ReleaseBuild"/>.
    /// Send unless one of those says no or the switch was turned off; a run that is not sent stays with its Add to rankings button.
    /// </summary>
    public static AutoSendAction Decide(AutoSendState state, bool eligible, bool alreadySent, bool releaseBuild)
    {
        if (!releaseBuild || !eligible || alreadySent) return AutoSendAction.None;
        return IsOn(state) ? AutoSendAction.Send : AutoSendAction.None;
    }

    /// <summary>The stored value as a state; anything that isn't "on" or "off" is <see cref="AutoSendState.Unset"/>, which behaves as on.</summary>
    public static AutoSendState Parse(string? stored) => stored?.Trim().ToLowerInvariant() switch
    {
        "on" => AutoSendState.On,
        "off" => AutoSendState.Off,
        _ => AutoSendState.Unset,
    };

    /// <summary>What to store for a state; null (the key removed) for never touched. The switch always stores "on" or "off".</summary>
    public static string? Store(AutoSendState state) => state switch
    {
        AutoSendState.On => "on",
        AutoSendState.Off => "off",
        _ => null,
    };

    // ── the words ([device] is what the app calls this kind of device) ──

    public const string SettingLabel = "Share results with the rankings";

    /// <summary>The line under the switch in My PC while it is on.</summary>
    public static string SettingHelp(string device = ShareLinks.Device) => $"Your {device}'s model, specs and scores. No name or account.";

    /// <summary>The line under the switch while it is off.</summary>
    public static string SettingHelpOff(string device = ShareLinks.Device) => $"Results stay on this {device}.";
}
