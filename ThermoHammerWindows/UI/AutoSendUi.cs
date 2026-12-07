using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// AUTO-SEND — the saved switch, the decision for a result on screen, and the
// switch row in My PC. The rule (send unless the switch was turned off) is
// AutoSend.Decide; this is the part that talks to settings.json and the screen.
// There is no question: a PC that never touched the switch is on.
// ─────────────────────────────────────────────────────────────────────────────

public static class AutoSendUi
{
    /// <summary>The saved switch; Unset (it was never touched, which behaves as on) when the key is absent or unreadable.</summary>
    public static AutoSendState State => AutoSend.Parse(Settings.String(AutoSend.Key));

    /// <summary>Only the switch in My PC writes this, and always an explicit "on" or "off".</summary>
    private static void Set(AutoSendState state) => Settings.Set(AutoSend.Key, AutoSend.Store(state));

    /// <summary>The app's own checks (`--autoBenchmark`, `--autoStress`, screenshots) run unattended: they never send, whatever the switch says.</summary>
    private static bool Automated => App.AutoBenchmark || App.AutoStress || App.Flag("--screenshot") || App.Flag("--headlessBenchmark");

    /// <summary>
    /// A result of a run that just finished is on screen: [eligible] it can be sent now (what the Add to rankings button needs),
    /// [alreadySent] it is on the board or on its way. Sends it with [send] — the Add to rankings button's own path — unless the switch was
    /// turned off, this is a debug build or an unattended check; nothing is asked.
    /// </summary>
    public static void OnResult(bool eligible, bool alreadySent, Action send)
    {
        if (AutoSend.Decide(State, eligible, alreadySent, AutoSend.ReleaseBuild && !Automated) == AutoSendAction.Send) send();
    }

    // ── My PC ──

    /// <summary>
    /// The row at the bottom of My PC: the switch and what it sends. It shows on for a PC that never touched it, and a toggle stores an
    /// explicit "on" or "off". Turning it on only keeps the choice — runs already made are not sent (each has its own Add to rankings).
    /// </summary>
    public static FrameworkElement SettingRow()
    {
        var words = Ui.VStack(4, D.Title(AutoSend.SettingLabel), D.Caption(AutoSend.SettingHelp(), 12, D.Ink2));
        var toggle = Switch(AutoSend.SettingLabel, AutoSend.IsOn(State), on =>
        {
            Set(on ? AutoSendState.On : AutoSendState.Off);
            AppTelemetry.LogAutoSendSetting(on);
        });
        return D.Card(D.Row(14, words.Grow(), toggle), 16);
    }

    /// <summary>A switch: teal with the knob on the right when on. Named for screen readers with its state.</summary>
    private static Button Switch(string name, bool on, Action<bool> changed)
    {
        var knob = new Ellipse { Width = 20, Height = 20, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(3, 0, 3, 0) };
        var track = new Border { Width = 48, Height = 28, CornerRadius = new CornerRadius(14), BorderThickness = new Thickness(1), Child = knob };
        Button? button = null;
        void Paint()
        {
            knob.HorizontalAlignment = on ? HorizontalAlignment.Right : HorizontalAlignment.Left;
            knob.Fill = (on ? D.Bg : D.Ink1).Brush();
            track.Background = (on ? D.Teal : D.Raised).Brush();
            track.BorderBrush = (on ? D.Teal : D.Hair2).Brush();
            AutomationProperties.SetName(button!, $"{name}, {(on ? "on" : "off")}");
        }
        button = Ui.Button(track, () => { on = !on; Paint(); changed(on); }, Colors.Transparent, 14, 4, 8);
        button.MinHeight = 44;
        button.VerticalAlignment = VerticalAlignment.Center;
        Paint();
        return button;
    }
}
