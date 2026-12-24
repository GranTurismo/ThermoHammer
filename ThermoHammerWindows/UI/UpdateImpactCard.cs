using System.Globalization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

/// <summary>
/// The stress test across a Windows update, on Home: the PC compared with itself. Prompt: Windows changed and there's no usable stress
/// test since — run the same one again. Result: before → after, medians of like-for-like clean runs, called lower or higher only when the
/// change is bigger than normal run-to-run noise. Wording is temporal ("after the update"), never causal.
/// </summary>
public sealed class UpdateImpactCard : Grid
{
    public UpdateImpactCard(UpdateImpact.Insight insight, Action<RunRecord> onRetest, Action onDismiss)
    {
        Children.Add(insight switch
        {
            UpdateImpact.Prompt p => PromptCard(p, onRetest, onDismiss),
            UpdateImpact.Comparison c => ComparisonCard(c, onRetest, onDismiss),
            _ => new Grid(),
        });
    }

    private static FrameworkElement PromptCard(UpdateImpact.Prompt p, Action<RunRecord> retest, Action dismiss)
    {
        string now = p.NowOsVersion != p.Last.OsVersion || string.IsNullOrEmpty(p.NowOsBuild) ? p.NowOsVersion : $"{p.NowOsVersion} ({p.NowOsBuild})";
        return HomeCard.View(Icons.Update, D.Ice, $"Windows {now} is new since your last heat test",
            $"Your last one kept {p.Last.Capacity:0.0}% of its speed ({Settings(p.Last)}, {Date(p.Last.Timestamp)}). " +
            $"Run the same test to see whether the update changed how your {ShareLinks.Device} holds up.",
            D.Small("Run the same test", () => retest(p.Last), D.Teal), dismiss);
    }

    private static FrameworkElement ComparisonCard(UpdateImpact.Comparison c, Action<RunRecord> retest, Action dismiss)
    {
        var tint = c.Verdict switch { UpdateImpact.Verdict.Slower => D.Amber, UpdateImpact.Verdict.Faster => D.Teal, _ => D.Ink1 };
        string verdict = c.Verdict switch
        {
            UpdateImpact.Verdict.Slower => "Lower after the update", UpdateImpact.Verdict.Faster => "Higher after the update", _ => "No clear change",
        };
        var head = D.Row(8, D.Title("Heat test after the update").Grow(), D.Icon(Icons.Close, "Dismiss", dismiss));
        var sides = Ui.HStack(12, Side("Before", c.Before, false).Grow(), Icons.Of(Icons.Arrow, D.Ink2, 20).Align(HorizontalAlignment.Center, VerticalAlignment.Center),
            Side("After", c.After, true).Grow());
        var rows = new List<UIElement>
        {
            head, D.Pill($"{verdict} · {Signed(c.DeltaPts)} pts", tint), sides,
            D.Body(c.Verdict == UpdateImpact.Verdict.NoClearChange
                ? $"Within normal run-to-run variation (±{c.ThresholdPts:0} pts). Nothing here shows the update changed your {ShareLinks.Device}."
                : $"Bigger than normal run-to-run variation (±{c.ThresholdPts:0} pts) for this {ShareLinks.Device} and test."),
            D.Caption("Same PC, same settings, clean runs only. This shows what changed after the update — not what caused it. " +
                      "Room temperature, dust in the fans and the power plan still matter."),
        };
        if (c.Weak)
        {
            rows.Add(D.Caption($"Based on {Runs(c.Before.Runs.Count)} before and {Runs(c.After.Runs.Count)} after — run again to confirm.", 14, D.Amber));
            rows.Add(D.Small("Run again to confirm", () => retest(c.Before.Latest), D.Teal).Align(HorizontalAlignment.Left));
        }
        return D.Card(Ui.VStack(12, [.. rows]));
    }

    private static FrameworkElement Side(string tag, UpdateImpact.Side side, bool right)
    {
        var a = right ? TextAlignment.Right : TextAlignment.Left;
        var h = right ? HorizontalAlignment.Right : HorizontalAlignment.Left;
        var col = Ui.VStack(3, D.Eyebrow(tag).Align(h),
            D.Num($"{side.Median:0.0}%", 26, align: a),
            D.Caption($"Windows {side.Latest.OsVersion}" + (string.IsNullOrEmpty(side.Latest.OsBuild) ? "" : $" ({side.Latest.OsBuild})"), 14).Also(t => t.TextAlignment = a),
            D.Mono(side.Runs.Count == 1 ? "1 run" : $"median of {side.Runs.Count} runs", 14, D.Ink1, Forge.W.Regular, a));
        return col;
    }

    /// <summary>Proper minus sign; an exact zero stays unsigned.</summary>
    private static string Signed(double v) => v > 0.05 ? $"+{v:0.0}" : v < -0.05 ? $"−{-v:0.0}" : "0.0";
    private static string Runs(int n) => n == 1 ? "1 run" : $"{n} runs";
    private static string Settings(RunRecord r) =>
        $"{(r.DurationType switch { 0 => "5 min", 1 => "15 min", 2 => "30 min", _ => "?" })}, {(r.ThreadingType == 0 ? "1 thread" : "multi-thread")}";
    private static string Date(double ts) =>
        DateTimeOffset.FromUnixTimeMilliseconds((long)(ts * 1000)).LocalDateTime.ToString("d MMM", CultureInfo.InvariantCulture);
}

/// <summary>
/// The cards that come and go on Home (a challenge, its answer, an update, runs waiting to be sent), all alike: an icon on its circle, a
/// title, one line, what to press, and a small cross that puts it away.
/// </summary>
public static class HomeCard
{
    public static SoftBorder View(string icon, Color tint, string title, string? text, FrameworkElement action, Action? dismiss, string dismissName = "Not now")
    {
        var words = Ui.VStack(2, D.Title(title, 17));
        if (text != null) words.Children.Add(D.Body(text));
        words.Children.Add(action.Align(HorizontalAlignment.Left).Pad(0, 10, 0, 0));
        var g = D.Row(14, D.IconCircle(icon, tint).Also(e => e.VerticalAlignment = VerticalAlignment.Top), words.Grow(),
            dismiss != null ? D.Icon(Icons.Close, dismissName, dismiss).Also(e => { e.VerticalAlignment = VerticalAlignment.Top; e.Margin = new Thickness(0, -8, -8, 0); }) : null);
        return D.Card(g, 20);
    }
}

public static class UiExtensions
{
    /// <summary>Runs [act] on the element and returns it (a setting the builders don't take).</summary>
    public static T Also<T>(this T e, Action<T> act) { act(e); return e; }
}
