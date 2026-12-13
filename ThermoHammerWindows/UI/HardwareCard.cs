using System.Windows;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

/// <summary>
/// What a device is made of, in plain words: Cores, Max clock, Base clock, RAM (<see cref="SpecsText"/>). The card on a run's page (the server's
/// ready-written `hardware` rows) and the rows in My PC's card (this PC's own specs, Windows' base clock and memory type and speed included) are
/// this one: a quiet label, and its value on the right, a hairline between the rows. Nothing when there is nothing to say — an older server, or
/// a PC Windows tells nothing about, shows no card and no rows.
/// </summary>
public static class HardwareCard
{
    /// <summary>The rows that have both a label and a value.</summary>
    private static List<SpecRow> Lines(IReadOnlyCollection<SpecRow>? rows) =>
        (rows ?? []).Where(r => !string.IsNullOrWhiteSpace(r.Label) && !string.IsNullOrWhiteSpace(r.Value)).ToList();

    /// <summary>The rows alone, hairlines between them (null when there are none): a label in the quiet ink, its value in Space Grotesk on the right.</summary>
    public static FrameworkElement? Rows(IReadOnlyCollection<SpecRow>? rows)
    {
        var lines = Lines(rows);
        if (lines.Count == 0) return null;
        var col = Ui.VStack(0);
        for (int i = 0; i < lines.Count; i++)
        {
            var r = lines[i];
            var value = Ui.Text(r.Value, 16, D.Ink0, Forge.W.Bold, display: true, wrap: true, align: TextAlignment.Right);
            value.MaxWidth = 320;
            var line = D.Row(12, Ui.Text(r.Label, 15, D.Ink1, ui: true, wrap: true).Grow(), value);
            col.Children.Add(new System.Windows.Controls.Border
            {
                Child = line, MinHeight = 48, Padding = new Thickness(0, 11, 0, 11),
                BorderBrush = D.Divider.Brush(), BorderThickness = new Thickness(0, i == 0 ? 0 : 1, 0, 0),
            });
        }
        return col;
    }

    public static FrameworkElement? Of(IReadOnlyCollection<SpecRow>? rows, string title = "Hardware")
    {
        if (Rows(rows) is not { } list) return null;
        return D.Card(Ui.VStack(6, D.Eyebrow(title), list), 16);
    }
}
