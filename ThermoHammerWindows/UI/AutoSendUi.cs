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

    /// <summary>The switch is on in a build that really sends: a result of a run that just finished goes to the rankings by itself.</summary>
    public static bool SendsByItself => AutoSend.IsOn(State) && AutoSend.ReleaseBuild && !Automated;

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
        bool on0 = AutoSend.IsOn(State);
        var help = D.Caption(on0 ? AutoSend.SettingHelp() : AutoSend.SettingHelpOff(), 13, D.Ink1);
        var words = Ui.VStack(4, D.Label(AutoSend.SettingLabel, 16, D.Ink0, Forge.W.Bold), help);
        var toggle = Switch(AutoSend.SettingLabel, on0, on =>
        {
            Set(on ? AutoSendState.On : AutoSendState.Off);
            AppTelemetry.LogAutoSendSetting(on);
            help.Text = on ? AutoSend.SettingHelp() : AutoSend.SettingHelpOff();
        });
        return D.Card(D.Row(14, words.Grow(), toggle), 16);
    }

    /// <summary>A switch: teal with the knob on the right when on. Named for screen readers with its state.</summary>
    private static Button Switch(string name, bool on, Action<bool> changed)
    {
        var knob = new Ellipse { Width = 24, Height = 24, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(4, 0, 4, 0) };
        var track = new Border { Width = 52, Height = 32, CornerRadius = new CornerRadius(16), BorderThickness = new Thickness(1), Child = knob };
        Button? button = null;
        void Paint()
        {
            knob.HorizontalAlignment = on ? HorizontalAlignment.Right : HorizontalAlignment.Left;
            knob.Fill = (on ? D.OnTeal : D.Ink1).Brush();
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
