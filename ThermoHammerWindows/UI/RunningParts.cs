using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Media;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// THE WAIT, DRAWN, on the dark stage — a progress ring with the percent and the
// time left, the five steps (Done · Testing now · Next · Waiting), the PC's
// temperature and battery, and one calm tip. The same panel is the screen between
// tests (big, in the middle) and the column beside a test's own picture (smaller,
// at the left), so the wait looks the same wherever the run is. Everything here
// is drawn from numbers the benchmark already has (RunProgress, RunSteps, the
// telemetry); the panel invents none.
// ─────────────────────────────────────────────────────────────────────────────

/// <summary>What the panel shows now.</summary>
public sealed record RunSnapshot(int Percent, string Sub, IReadOnlyList<StepRow> Steps, string Temp, string? TempWord, Color TempColor,
    string? Battery, string? BatteryWord, string Tip)
{
    /// <summary>Changes when anything the panel shows changes (the panel redraws only then).</summary>
    public string Key => $"{Percent}|{Sub}|{string.Join(",", Steps.Select(s => s.State))}|{Temp}|{TempWord}|{Battery}|{BatteryWord}|{Tip}";
}

/// <summary>The ring: a faint track, a mint arc for the share done from the top clockwise, the percent big in the middle and the time left under it.</summary>
public sealed class ProgressRing : FrameworkElement
{
    protected override System.Windows.Automation.Peers.AutomationPeer OnCreateAutomationPeer() => new ChartPeer(this);

    private readonly double size, thickness;
    private int percent;
    private string sub = "";

    public ProgressRing(double size)
    {
        this.size = size;
        thickness = Math.Max(8, size * 0.05);
        Width = Height = size;
        HorizontalAlignment = HorizontalAlignment.Center;
        AutomationProperties.SetName(this, "Progress");
    }

    public void Set(int percent, string sub)
    {
        if (percent == this.percent && sub == this.sub) return;
        this.percent = percent;
        this.sub = sub;
        AutomationProperties.SetName(this, $"Progress: {percent} percent. {sub}");
        InvalidateVisual();
    }

    protected override void OnRender(DrawingContext dc)
    {
        double r = (size - thickness) / 2;
        var c = new Point(size / 2, size / 2);
        var track = Stage.Track.Pen(thickness);
        dc.DrawEllipse(null, track, c, r, r);
        double f = Math.Clamp(percent / 100.0, 0, 1);
        var pen = Stage.Teal.Pen(thickness, cap: PenLineCap.Round);
        if (f >= 0.999) dc.DrawEllipse(null, pen, c, r, r);
        else if (f > 0)
        {
            double end = -Math.PI / 2 + 2 * Math.PI * f;
            var geometry = new StreamGeometry();
            using (var g = geometry.Open())
            {
                g.BeginFigure(new Point(c.X, c.Y - r), false, false);
                g.ArcTo(new Point(c.X + r * Math.Cos(end), c.Y + r * Math.Sin(end)), new Size(r, r), 0, f > 0.5, SweepDirection.Clockwise, true, false);
            }
            geometry.Freeze();
            dc.DrawGeometry(null, pen, geometry);
        }
        dc.DrawText($"{percent}%", size * 0.3, Stage.Ink0, new Point(c.X, c.Y - size * 0.02), 0.5, 0.5, Forge.W.Bold, tracking: -size * 0.009);
        if (sub.Length > 0) dc.DrawText(sub, Math.Max(13, size * 0.067), Stage.Ink1, new Point(c.X, c.Y + size * 0.2), 0.5, 0.5);
    }
}

/// <summary>One step's mark: a mint disc with a tick (done), a ring with a mint dot (testing now), an empty ring (next, waiting).</summary>
public sealed class StepMark : FrameworkElement
{
    private readonly StepState state;

    public StepMark(StepState state)
    {
        this.state = state;
        Width = Height = 26;
        VerticalAlignment = VerticalAlignment.Center;
        IsHitTestVisible = false;
    }

    protected override void OnRender(DrawingContext dc)
    {
        var c = new Point(13, 13);
        switch (state)
        {
            case StepState.Done:
                dc.DrawEllipse(Stage.Teal.Brush(), null, c, 13, 13);
                var tick = new StreamGeometry();
                using (var g = tick.Open())
                {
                    g.BeginFigure(new Point(7.5, 13.5), false, false);
                    g.LineTo(new Point(11.5, 17.5), true, true);
                    g.LineTo(new Point(18.5, 9), true, true);
                }
                tick.Freeze();
                var pen = new Pen(Stage.OnTeal.Brush(), 2.2) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round, LineJoin = PenLineJoin.Round };
                pen.Freeze();
                dc.DrawGeometry(null, pen, tick);
                break;
            case StepState.Now:
                dc.DrawEllipse(Stage.Teal.WithAlpha(0.14).Brush(), Stage.Teal.WithAlpha(0.7).Pen(2), c, 12, 12);
                dc.DrawEllipse(Stage.Teal.Brush(), null, c, 5, 5);
                break;
            default:
                dc.DrawEllipse(null, Stage.StepOff.Pen(2), c, 12, 12);
                break;
        }
    }
}

/// <summary>
/// The panel: the ring, the steps card, the temperature and battery tiles, the tip. [ringSize] 240 in the middle of the window, smaller beside a
/// test; a column [width] wide (the side one is scaled down by its Viewbox when the window is short).
/// </summary>
public sealed class RunPanel : Border
{
    private readonly ProgressRing ring;
    private readonly ContentControl steps = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch };
    private readonly TextBlock tempValue = Ui.Text("", 26, Stage.Ink0, Forge.W.Bold, display: true);
    private readonly TextBlock tempWord = Ui.Text("", 14, Stage.Teal, Forge.W.Bold, ui: true);
    private readonly TextBlock batteryValue = Ui.Text("", 26, Stage.Ink0, Forge.W.Bold, display: true);
    private readonly TextBlock batteryWord = Ui.Text("", 14, Stage.Ink1, Forge.W.Medium, ui: true);
    private readonly TextBlock tip = Ui.Text("", 15, Stage.Ink1, ui: true, wrap: true, align: TextAlignment.Center);
    private readonly Border tempTile, batteryTile;
    private readonly System.Windows.Controls.Primitives.UniformGrid tiles = new() { Rows = 1 };
    private string key = "";

    public RunPanel(double ringSize, double width)
    {
        ring = new ProgressRing(ringSize);
        tempWord.Margin = batteryWord.Margin = new Thickness(8, 0, 0, 4);
        tempWord.VerticalAlignment = batteryWord.VerticalAlignment = VerticalAlignment.Bottom;
        tempTile = Tile("Temperature", tempValue, tempWord);
        batteryTile = Tile("Battery", batteryValue, batteryWord);
        var col = Ui.VStack(18, ring, steps, tiles, tip);
        Width = width;
        Child = col;
    }

    private static Border Tile(string label, TextBlock value, TextBlock word)
    {
        var line = new WrapPanel { Orientation = Orientation.Horizontal };
        line.Children.Add(value);
        line.Children.Add(word);
        var tile = D.Card(Ui.VStack(2, Ui.Text(label, 14, Stage.Ink1, Forge.W.Medium, ui: true, wrap: true), line), 12, Stage.Hair, Stage.Surface, 22);
        tile.Padding = new Thickness(16, 14, 16, 14);
        return tile;
    }

    /// <summary>The five (or fewer) steps in one card, each with its mark, its name and where it stands.</summary>
    private static FrameworkElement StepsCard(IReadOnlyList<StepRow> rows)
    {
        var col = Ui.VStack(0);
        foreach (var r in rows)
        {
            bool now = r.State == StepState.Now, done = r.State == StepState.Done;
            var name = Ui.Text(r.Name, 17, now || done ? Stage.Ink0 : Stage.Ink1, now ? Forge.W.Bold : Forge.W.Medium, ui: true, wrap: true);
            var word = Ui.Text(r.Word, 15, now ? Stage.Teal : Stage.Ink2, now ? Forge.W.Bold : Forge.W.Regular, ui: true);
            var row = D.Row(14, new StepMark(r.State), name.Grow(), word);
            var line = new Border { Child = row, MinHeight = 44, Padding = new Thickness(0, 7, 0, 7) };
            AutomationProperties.SetName(line, $"{r.Name}: {r.Word}");
            col.Children.Add(line);
        }
        return D.Card(col, 16, Stage.Hair, Stage.Surface).Also(b => b.Padding = new Thickness(20, 8, 20, 8));
    }

    public void Update(RunSnapshot s)
    {
        if (s.Key == key) return;
        key = s.Key;
        ring.Set(s.Percent, s.Sub);
        steps.Content = StepsCard(s.Steps);
        tempValue.Text = s.Temp;
        tempWord.Text = s.TempWord ?? "";
        tempWord.Foreground = s.TempColor.Brush();
        batteryValue.Text = s.Battery ?? "";
        batteryWord.Text = s.BatteryWord ?? "";
        tip.Text = s.Tip;
        // a desktop has no battery: its temperature tile has the row to itself (a collapsed child would still take a cell)
        tiles.Children.Clear();
        tempTile.Margin = new Thickness(0, 0, s.Battery == null ? 0 : 6, 0);
        batteryTile.Margin = new Thickness(6, 0, 0, 0);
        tiles.Children.Add(tempTile);
        if (s.Battery != null) tiles.Children.Add(batteryTile);
    }
}
