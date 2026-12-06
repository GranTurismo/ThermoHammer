using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// AUTO-SEND — the saved choice, the one-time question on a result, and the switch
// in My PC. The rule (when to ask, send or leave it) is AutoSend.Decide; this is
// the part that talks to settings.json and the screen.
// ─────────────────────────────────────────────────────────────────────────────

public static class AutoSendUi
{
    /// <summary>The saved choice; not answered yet when the key is absent.</summary>
    public static AutoSendState State => AutoSend.Parse(Settings.String(AutoSend.Key));

    private static void Set(AutoSendState state) => Settings.Set(AutoSend.Key, AutoSend.Store(state));

    /// <summary>The app's own checks (`--autoBenchmark`, `--autoStress`, screenshots) run unattended: they never send, whatever was chosen.</summary>
    private static bool Automated => App.AutoBenchmark || App.AutoStress || App.Flag("--screenshot") || App.Flag("--headlessBenchmark");

    private static bool asking;

    /// <summary>
    /// A result of a run that just finished is on screen: [eligible] it can be sent now (what the Add to rankings button needs),
    /// [alreadySent] it is on the board or on its way. Sends it with [send] — the Add to rankings button's own path — or asks once first.
    /// </summary>
    public static void OnResult(bool eligible, bool alreadySent, Action send)
    {
        switch (AutoSend.Decide(State, eligible, alreadySent, AutoSend.ReleaseBuild && !Automated))
        {
            case AutoSendAction.Send: send(); break;
            case AutoSendAction.Ask: Ask(send); break;
        }
    }

    /// <summary>
    /// The one-time question. Add it: on, and [send] now. Not now, or closing it (Esc): off — the Add to rankings button stays as it was.
    /// The answer is kept either way, so it is never asked twice.
    /// </summary>
    private static void Ask(Action send)
    {
        if (asking) return;
        asking = true;
        bool answered = false;
        Action close = () => { };
        void Answer(bool add)
        {
            if (answered) return;
            answered = true;
            asking = false;
            Set(add ? AutoSendState.On : AutoSendState.Off);
            AppTelemetry.LogAutoSendChoice(add);
            close();
            if (add) send();
        }
        var col = Ui.VStack(14, D.Title(AutoSend.AskTitle, 20), D.Body(AutoSend.AskBody()),
            Ui.HStack(10, D.Secondary(AutoSend.NotNow, () => Answer(false), height: 48).Grow(),
                D.Primary(AutoSend.AddIt, () => Answer(true), height: 48).Grow()).Pad(0, 6, 0, 0));
        close = Sheets.Show(D.Sheet(col, 440), closed: () => Answer(false));
    }

    // ── My PC ──

    /// <summary>
    /// The row at the bottom of My PC: the switch and what it sends. Turning it on only keeps the choice — runs already made are not
    /// sent (each has its own Add to rankings).
    /// </summary>
    public static FrameworkElement SettingRow()
    {
        var words = Ui.VStack(4, D.Title(AutoSend.SettingLabel), D.Caption(AutoSend.SettingHelp(), 12, D.Ink2));
        var toggle = Switch(AutoSend.SettingLabel, State == AutoSendState.On, on =>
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
