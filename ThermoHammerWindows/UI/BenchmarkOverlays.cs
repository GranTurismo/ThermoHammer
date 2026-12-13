using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// BENCHMARK OVERLAYS — the testing strip's Cancel (hold it, so a stray click can't
// end a run: Android's StageHoldAbort) and "Test stopped" (Android's
// ManualCancelledOverlay).
// ─────────────────────────────────────────────────────────────────────────────

/// <summary>
/// Cancel, 44 px high: the ring and the word in a pill the whole of which can be held. The ring (<see cref="HoldToAbort"/>) does the holding —
/// a press anywhere on the pill is passed on to it — and the label reads "Keep holding…" while it fills.
/// </summary>
public sealed class HoldToAbortButton : Border
{
    private readonly HoldToAbort ring;
    private readonly TextBlock label = Ui.Text("Hold to cancel", 14, D.Ink0, Forge.W.Bold, ui: true);

    public HoldToAbortButton(Action onAbort)
    {
        ring = new HoldToAbort(onAbort, 32) { ToolTip = null };
        var row = D.Row(8, ring, label);
        Child = row;
        Height = 44;
        Padding = new Thickness(6, 0, 14, 0);
        CornerRadius = new CornerRadius(22);
        Background = D.Raised.WithAlpha(0.9).Brush();
        BorderBrush = D.Ember.WithAlpha(0.45).Brush();
        BorderThickness = new Thickness(1);
        Cursor = Cursors.Hand;
        AutomationProperties.SetName(this, "Cancel the test: press and hold");
        // the ring takes the capture when it is pressed; a press on the rest of the pill starts the same hold
        PreviewMouseLeftButtonDown += (_, e) =>
        {
            if (ring.IsMouseOver) return;
            e.Handled = true;
            ring.RaiseEvent(new MouseButtonEventArgs(Mouse.PrimaryDevice, e.Timestamp, MouseButton.Left) { RoutedEvent = MouseLeftButtonDownEvent, Source = ring });
        };
        ring.GotMouseCapture += (_, _) => label.Text = "Keep holding…";
        ring.LostMouseCapture += (_, _) => label.Text = "Hold to cancel";
    }
}

/// <summary>The benchmark was stopped by hand: nothing was scored and nothing is kept (Android's "TEST CANCELLED").</summary>
public sealed class ManualCancelled : Grid
{
    public ManualCancelled(Action onDismiss)
    {
        Background = Color.FromArgb(200, 0, 0, 0).Brush();
        var card = Overlays.Card(Ui.VStack(14,
            D.Title("Test stopped", 20),
            D.Body("The run was stopped by hand, so nothing was scored — a part-measured run wouldn't be fair to compare."),
            D.Primary("OK", onDismiss, height: 48)), 400);
        card.HorizontalAlignment = HorizontalAlignment.Center;
        card.VerticalAlignment = VerticalAlignment.Center;
        Children.Add(card);
    }
}
