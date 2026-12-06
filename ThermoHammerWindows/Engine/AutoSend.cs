namespace ThermoHammer.Engine;

/// <summary>Whether this PC adds its finished runs to the public rankings by itself: not asked yet, yes, or no.</summary>
public enum AutoSendState { Unset, On, Off }

/// <summary>What to do with a result that was just shown: ask once, send it, or leave it to the Add to rankings button.</summary>
public enum AutoSendAction { Ask, Send, None }

/// <summary>
/// AUTO-SEND — a finished benchmark goes to the public rankings without a click once the user has agreed (one question, on the first
/// result that can be sent). Only about a quarter of the finished runs were ever sent by hand, so the rest never got the server's
/// "Faster than N%" line, a challenge link or a page on the website. The answer is kept in settings.json and can be changed in My PC.
/// The same rule and words as Android and iOS. No Windows calls here (the tests run it on plain .NET); what is sent is unchanged.
/// </summary>
public static class AutoSend
{
    /// <summary>settings.json's key: "on" or "off"; absent is <see cref="AutoSendState.Unset"/>.</summary>
    public const string Key = "autoSend";

    /// <summary>A debug build never sends by itself (a developer's run must not reach the live rankings).</summary>
    public static readonly bool ReleaseBuild =
#if DEBUG
        false;
#else
        true;
#endif

    /// <summary>
    /// [eligible]: the run can be sent today, which is what the Add to rankings button needs (verified, every section scored, online);
    /// [alreadySent]: it is on the board already or going there now, so it is never sent twice; [releaseBuild]: <see cref="ReleaseBuild"/>.
    /// </summary>
    public static AutoSendAction Decide(AutoSendState state, bool eligible, bool alreadySent, bool releaseBuild)
    {
        if (!releaseBuild || !eligible || alreadySent) return AutoSendAction.None;
        return state switch
        {
            AutoSendState.Unset => AutoSendAction.Ask,
            AutoSendState.On => AutoSendAction.Send,
            _ => AutoSendAction.None,
        };
    }

    /// <summary>The stored value as a state; anything that isn't "on" or "off" is not answered yet (so the app asks rather than sends).</summary>
    public static AutoSendState Parse(string? stored) => stored?.Trim().ToLowerInvariant() switch
    {
        "on" => AutoSendState.On,
        "off" => AutoSendState.Off,
        _ => AutoSendState.Unset,
    };

    /// <summary>What to store for a state; null (the key removed) for not answered yet.</summary>
    public static string? Store(AutoSendState state) => state switch
    {
        AutoSendState.On => "on",
        AutoSendState.Off => "off",
        _ => null,
    };

    // ── the words (the same on Android, iOS and Windows; [device] is what the app calls this kind of device) ──

    public const string AskTitle = "Add your score to the public rankings?";
    public const string AddIt = "Add it", NotNow = "Not now";
    public const string SettingLabel = "Add my results to the rankings automatically";

    /// <summary>The question's text: what is sent, what is not, and where to change it.</summary>
    public static string AskBody(string device = ShareLinks.Device) =>
        $"Your {device}'s model, its scores and the test numbers are added to the public rankings, so you can see how it compares. " +
        "No name, account or personal data is sent. Later runs are added automatically. " +
        $"You can change this any time in My {device}.";

    /// <summary>The line under the switch in My PC.</summary>
    public static string SettingHelp(string device = ShareLinks.Device) => $"Your {device}'s model and scores. No name or account.";
}
