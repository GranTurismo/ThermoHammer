using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

/// <summary>
/// Two runs from the rankings head to head (redesign polish B1): run A (teal) and run B (ice) side by side — model, OS, the score and
/// "Verified" — then who is faster overall, the five sections with a bar from the centre toward the leader, each opening into its
/// tests' numbers, and the facts of both machines. The rankings open it with both runs loaded; Swap and Close are in its footer.
/// </summary>
public static class BenchmarkCompareView
{
    public static Color ColorA => D.Teal;
    public static Color ColorB => D.Ice;

    public static Color Of(Lead lead) => lead == Lead.A ? ColorA : lead == Lead.B ? ColorB : D.Ink1;

    public static FrameworkElement Body(BenchmarkComparison c, BenchmarkDto ea, int rankA, BenchmarkDto eb, int rankB)
    {
        bool same = CompareWords.SameModel(ea.Name, eb.Name);
        var col = Ui.VStack(18);
        col.Children.Add(Pair(Side(ea, rankA, c.A, same ? "This run" : "Run A", ColorA), Side(eb, rankB, c.B, same ? "That run" : "Run B", ColorB)));
        col.Children.Add(D.Title(CompareWords.BenchmarkVerdict(c.A.TotalScore, c.B.TotalScore, ea.Name, eb.Name, same), 24));

        // the five sections, in the result's order; one missing on both sides isn't listed
        var sections = SectionScores.Keys.Select(k => c.Sections.FirstOrDefault(s => string.Equals(s.Key, k, StringComparison.OrdinalIgnoreCase)))
            .Where(s => s != null && (s.ScoreA != null || s.ScoreB != null)).Select(s => s!).ToList();
        int scaleTo = Math.Max(25, sections.Select(s => CompareWords.Lead(s.ScoreA, s.ScoreB)?.Percent ?? 0).DefaultIfEmpty(0).Max());
        col.Children.Add(D.Card(Ui.VStack(4, D.Row(8, D.Eyebrow("Section by section").Grow(), D.Caption("click a section for its tests", 12, D.Ink2)),
            D.Rows(sections.Select(s => SectionRow(s, scaleTo)), 4)), 18));
        col.Children.Add(Facts(c, ea, eb));
        return col;
    }

    /// <summary>Two elements in equal columns, 12 apart.</summary>
    private static Grid Pair(UIElement a, UIElement b)
    {
        var g = new Grid();
        g.ColumnDefinitions.Add(new ColumnDefinition());
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(12) });
        g.ColumnDefinitions.Add(new ColumnDefinition());
        Grid.SetColumn(b, 2);
        g.Children.Add(a);
        g.Children.Add(b);
        return g;
    }

    /// <summary>One side: its dot and letter, the model, its OS, the score big and "Verified" (the rankings keep verified runs only).</summary>
    private static FrameworkElement Side(BenchmarkDto e, int rank, BenchmarkDetail d, string label, Color color)
    {
        var col = Ui.VStack(6,
            D.Row(8, D.Dot(color, 10), D.Mono(label, 12, color, Forge.W.Bold)),
            D.Title(e.Name, 18),
            D.Mono(DeviceInfo.OsLabel(d.Os, d.OsVersion), 12, D.Ink2),
            D.Row(8, D.Mono(d.TotalScore.N0(), 34, D.Ink0, Forge.W.Bold), D.Caption("points", 13, D.Ink2).Pad(0, 14, 0, 0)),
            D.Row(6, Ui.Text("✓", 12, D.Teal, Forge.W.Bold), D.Caption(rank > 0 ? $"Verified · #{rank} in the rankings" : "Verified", 12, D.Ink1)));
        return D.Card(col, 18, color.WithAlpha(0.35));
    }

    /// <summary>
    /// A section: its name, A's score, a bar from the centre toward the leader in the leader's colour with "+N%", B's score; a section
    /// one side lacks shows "—" and no bar. A click opens its tests' numbers.
    /// </summary>
    private static FrameworkElement SectionRow(ComparedSection s, int scaleTo)
    {
        var lead = CompareWords.Lead(s.ScoreA, s.ScoreB);
        Color? leader = lead is { Even: false } l ? (l.ALeads ? ColorA : ColorB) : null;
        var chevron = Ui.Text(s.Groups.Count > 0 ? "⌄" : "", 15, D.Ink2);
        var g = new Grid { Background = Brushes.Transparent, MinHeight = 40 };
        foreach (var w in new[] { new GridLength(140), new GridLength(84), new GridLength(1, GridUnitType.Star), new GridLength(84), new GridLength(22) })
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(FrameworkElement e, int column) { e.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(e, column); g.Children.Add(e); }
        Put(D.Row(8, D.Dot(D.Section(s.Key)), D.Title(D.SectionName(s.Key), 15)), 0);
        Put(D.Mono(s.ScoreA?.N0() ?? "—", 15, lead is { Even: false, ALeads: true } ? ColorA : D.Ink0, Forge.W.Bold, TextAlignment.Right), 1);
        Put(new CenterBar(lead, leader, scaleTo) { Height = 28, Margin = new Thickness(12, 0, 12, 0) }, 2);
        Put(D.Mono(s.ScoreB?.N0() ?? "—", 15, lead is { Even: false, ALeads: false } ? ColorB : D.Ink0, Forge.W.Bold), 3);
        Put(chevron.Align(HorizontalAlignment.Right, VerticalAlignment.Center), 4);
        AutomationProperties.SetName(g, $"{D.SectionName(s.Key)}: {s.ScoreA?.N0() ?? "none"} against {s.ScoreB?.N0() ?? "none"}" +
            (lead is { } x ? x.Even ? ", even" : $", {(x.ALeads ? "A" : "B")} leads by {x.Percent}%" : ""));

        var detail = Ui.VStack(8);
        detail.Visibility = Visibility.Collapsed;
        detail.Margin = new Thickness(0, 4, 0, 10);
        foreach (var grp in s.Groups) detail.Children.Add(Group(grp));
        if (s.Groups.Count > 0)
        {
            g.Cursor = Cursors.Hand;
            g.MouseLeftButtonUp += (_, _) =>
            {
                bool open = detail.Visibility != Visibility.Visible;
                detail.Visibility = open ? Visibility.Visible : Visibility.Collapsed;
                chevron.Text = open ? "⌃" : "⌄";
            };
        }
        return Ui.VStack(0, g, detail);
    }

    /// <summary>A test group inside a section: its title and points on both sides, then each measurement, the better one in its side's colour.</summary>
    private static FrameworkElement Group(ComparedGroup grp)
    {
        var col = Ui.VStack(6);
        col.Children.Add(Line(D.Eyebrow(grp.Title), grp.PointsA is { } a ? $"{a.N0()} pts" : "", grp.PointsB is { } b ? $"{b.N0()} pts" : "", grp.Duel, 12));
        foreach (var r in grp.Rows) col.Children.Add(Line(D.Caption(r.Label, 13), r.A ?? "—", r.B ?? "—", r.Duel, 13));
        return D.Card(col, 14, null, D.Raised, 12);
    }

    /// <summary>A label and A's and B's values in two right-aligned columns; the better value lit in its side's colour.</summary>
    private static Grid Line(FrameworkElement label, string a, string b, Duel d, double size)
    {
        var g = new Grid();
        g.ColumnDefinitions.Add(new ColumnDefinition());
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(150) });
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(150) });
        TextBlock V(string v, Lead side) => D.Mono(v, size, d.Winner == side ? Of(side) : D.Ink1, d.Winner == side ? Forge.W.Bold : Forge.W.Regular, TextAlignment.Right)
            .Also(t => { t.TextWrapping = TextWrapping.Wrap; t.Margin = new Thickness(8, 0, 0, 0); });
        label.VerticalAlignment = VerticalAlignment.Center;
        var va = V(a, Lead.A);
        var vb = V(b, Lead.B);
        Grid.SetColumn(va, 1);
        Grid.SetColumn(vb, 2);
        g.Children.Add(label);
        g.Children.Add(va);
        g.Children.Add(vb);
        return g;
    }

    /// <summary>Both machines, fact by fact.</summary>
    private static FrameworkElement Facts(BenchmarkComparison c, BenchmarkDto ea, BenchmarkDto eb)
    {
        var rows = new (string label, string? a, string? b)[]
        {
            ("Processor", c.A.SocModel, c.B.SocModel),
            ("Graphics", c.A.GpuName, c.B.GpuName),
            ("System", DeviceInfo.OsLabel(c.A.Os, c.A.OsVersion), DeviceInfo.OsLabel(c.B.Os, c.B.OsVersion)),
            ("Build", c.A.OsBuild, c.B.OsBuild),
            ("App", c.A.AppVersion, c.B.AppVersion),
            ("Run date", c.A.Date, c.B.Date),   // UTC, like the phones
            ("Runs on the rankings", ea.Runs.ToString(), eb.Runs.ToString()),
        };
        var col = Ui.VStack(10, D.Eyebrow("The two machines"));
        foreach (var (label, a, b) in rows)
        {
            var g = new Grid();
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(150) });
            g.ColumnDefinitions.Add(new ColumnDefinition());
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(12) });
            g.ColumnDefinitions.Add(new ColumnDefinition());
            var l = D.Caption(label, 13, D.Ink2);
            var va = D.Mono(a ?? "—", 12, D.Ink0).Also(t => t.TextWrapping = TextWrapping.Wrap);
            var vb = D.Mono(b ?? "—", 12, D.Ink0).Also(t => t.TextWrapping = TextWrapping.Wrap);
            Grid.SetColumn(va, 1);
            Grid.SetColumn(vb, 3);
            g.Children.Add(l);
            g.Children.Add(va);
            g.Children.Add(vb);
            col.Children.Add(g);
        }
        return D.Card(col, 18);
    }
}

/// <summary>
/// A lead as a bar from the centre: toward A (left) or B (right), in the leader's colour, as long as its lead against [scaleTo] % (the
/// largest lead of the five), with "+N%" at its tip; "Even" in the middle for a tie; nothing but the centre line when a side is missing.
/// </summary>
public sealed class CenterBar(CompareWords.SectionLead? lead, Color? color, int scaleTo) : FrameworkElement
{
    protected override System.Windows.Automation.Peers.AutomationPeer OnCreateAutomationPeer() => new ChartPeer(this);

    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight, mid = w / 2, y = h / 2, bar = 8;
        if (w < 20) return;
        dc.DrawRoundedRectangle(D.Ink0.WithAlpha(0.05).Brush(), null, new Rect(0, y - bar / 2, w, bar), bar / 2, bar / 2);
        dc.DrawLine(D.Hair2.Pen(1), new Point(Math.Round(mid) + 0.5, y - 9), new Point(Math.Round(mid) + 0.5, y + 9));
        if (lead is not { } l) return;
        if (l.Even || color is not { } c)
        {
            dc.DrawText("Even", 11, D.Ink2, new Point(mid, y - 10), 0.5, 1, Forge.W.Medium);
            return;
        }
        var label = Forge.Text(CompareWords.LeadText(l), 12, c, Forge.W.Bold);
        double room = mid - label.Width - 8;
        double len = Math.Max(bar, Math.Min(room, mid * Math.Min(1, l.Percent / (double)Math.Max(1, scaleTo))));
        var r = l.ALeads ? new Rect(mid - len, y - bar / 2, len, bar) : new Rect(mid, y - bar / 2, len, bar);
        dc.DrawRoundedRectangle(c.Brush(), null, r, bar / 2, bar / 2);
        double tx = l.ALeads ? r.Left - 6 - label.Width : r.Right + 6;
        dc.DrawText(label, new Point(tx, y - label.Height / 2));
    }
}
