using System.Windows;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

/// <summary>
/// What a device is made of, in plain words: Cores, Max clock, Base clock, RAM (<see cref="SpecsText"/>). The card on My PC (this PC's own specs)
/// and on a run's page (the server's ready-written `hardware` rows) are this one: a label, and its value on the right. Nothing when there
/// is nothing to say — an older server, or a PC Windows tells nothing about, shows no card.
/// </summary>
public static class HardwareCard
{
    public static FrameworkElement? Of(IReadOnlyCollection<SpecRow>? rows, string title = "Hardware")
    {
        var lines = (rows ?? []).Where(r => !string.IsNullOrWhiteSpace(r.Label) && !string.IsNullOrWhiteSpace(r.Value)).ToList();
        if (lines.Count == 0) return null;
        var col = Ui.VStack(10, D.Eyebrow(title));
        foreach (var r in lines)
            col.Children.Add(D.Row(12, D.Caption(r.Label, 13).Grow(), D.Mono(r.Value, 13, D.Ink0, Forge.W.Bold, TextAlignment.Right)
                .Also(t => { t.TextWrapping = TextWrapping.Wrap; t.MaxWidth = 320; })));
        return D.Card(col, 18);
    }
}
