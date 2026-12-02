using System.Globalization;
using System.Runtime.InteropServices;
using System.Windows;
using ThermoHammer.Engine;

namespace ThermoHammer;

/// <summary>
/// One window for challenge links. Windows starts a new ThermoHammer.exe for every thermohammer:// link it opens (a packaged desktop
/// app gets the link as its argument). The app's first window owns a named event; a later start with a link writes the run id for
/// it (challenge_inbox.txt next to settings.json — the running app's settings are already in memory, so they can't carry it), sets
/// the event and quits, and the running window shows the challenge and comes to the front.
/// </summary>
internal static class SingleInstance
{
    // Local\: this Windows session only — another user signed in on the same PC has their own app
    private const string EventName = @"Local\ThermoHammer.ChallengeLink";
    private const string Inbox = "challenge_inbox.txt";
    private const int AsfwAny = -1;

    private static EventWaitHandle? owned;
    private static readonly ManualResetEvent stop = new(false);
    private static bool listening;

    [DllImport("user32.dll")] private static extern bool AllowSetForegroundWindow(int processId);

    /// <summary>
    /// True when this process is the app's first window (it now owns the event), false when one is already running. Anything going
    /// wrong counts as the first: the app then starts as it always has.
    /// </summary>
    public static bool Claim()
    {
        try
        {
            var handle = new EventWaitHandle(false, EventResetMode.AutoReset, EventName, out bool created);
            if (created) { owned = handle; return true; }
            handle.Dispose();
            return false;
        }
        catch (Exception) { return true; }
    }

    /// <summary>Gives the challenge to the running window; false when there is none to take it (this process then starts the app itself).</summary>
    public static bool HandOff(int runId)
    {
        try
        {
            if (!EventWaitHandle.TryOpenExisting(EventName, out var handle)) return false;
            using (handle)
            {
                AppData.SaveText(Inbox, runId.ToString(CultureInfo.InvariantCulture));
                // this process was started by the click on the link, so it may let the running window come to the front
                AllowSetForegroundWindow(AsfwAny);
                handle.Set();
            }
            return true;
        }
        catch (Exception) { return false; }
    }

    /// <summary>The first window: waits for challenges handed over by later starts and passes each run id to <paramref name="received"/> on the UI thread.</summary>
    public static void Listen(Action<int> received)
    {
        if (owned is not { } handle || listening) return;
        listening = true;
        var dispatcher = Application.Current.Dispatcher;
        var t = new Thread(() =>
        {
            while (true)
            {
                // the window closed (Release): let go of the event here, where the wait on it ends
                if (WaitHandle.WaitAny([handle, stop]) != 0) { handle.Dispose(); return; }
                string path = Path.Combine(AppData.Dir, Inbox);
                int? id = null;
                try
                {
                    id = ChallengeLink.Parse("thermohammer:challenge/" + File.ReadAllText(path).Trim());
                    File.Delete(path);
                }
                catch (Exception) { }
                if (id is { } runId) dispatcher.BeginInvoke(() => received(runId));
            }
        }) { IsBackground = true, Name = "challenge-links" };
        t.Start();
    }

    /// <summary>The window closed: a link opened from now on starts the app again (instead of going to a process that is shutting down).</summary>
    public static void Release()
    {
        var handle = owned;
        owned = null;
        if (listening) stop.Set();
        else handle?.Dispose();
    }
}
