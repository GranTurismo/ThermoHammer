using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// THE KIT — the shared tokens (the Forge palette, the phones' values) and the
// pieces every screen is built from: titles, cards, pills, chips, buttons,
// segmented controls. Plain sentence case, one mint accent (go, good, you), ember
// only for heat and slowdown, everything else quiet on near-black. Headings and
// big numbers are Space Grotesk; body text is the platform's UI font (Segoe UI).
// ─────────────────────────────────────────────────────────────────────────────

public static class D
{
    // ── tokens ──
    public static readonly Color Bg = Forge.Bg, Surface = Forge.Surface, Raised = Forge.Raised, Interact = Forge.Interact;
    public static readonly Color Divider = Color.FromArgb(15, 255, 255, 255);   // white 6 %: rows inside cards
    public static readonly Color Hair = Color.FromArgb(18, 255, 255, 255);      // white 7 %: card borders
    public static readonly Color Hair2 = Color.FromArgb(46, 255, 255, 255);     // white 18 %: secondary buttons, chips
    public static readonly Color Ink0 = Forge.Ink0, Ink1 = Forge.Ink1;
    /// <summary>The quiet text (captions, labels): #8A9BA5 passes 4.5:1 on the ground and on cards (the instrument's #5A6B73 doesn't).</summary>
    public static readonly Color Ink2 = Forge.Hex(0x8A9BA5);
    /// <summary>Mint is "go, good, you". Ember (#FF8A5C, its label #FFB08A on dark) is heat and slowdown only; amber (#FFB545) is a notice.</summary>
    public static readonly Color Teal = Forge.Hex(0x3DE8C2), Amber = Forge.Hex(0xFFB545), Ember = Forge.Hex(0xFF8A5C),
        EmberText = Forge.Hex(0xFFB08A), Ice = Forge.Hex(0x5BC8FF);
    /// <summary>The text on a mint fill (#06090B).</summary>
    public static readonly Color OnTeal = Forge.Hex(0x06090B);
    /// <summary>The empty ring of a step that has not started (#3A4650).</summary>
    public static readonly Color StepOff = Forge.Hex(0x3A4650);
    public static readonly Color Cpu = Forge.Hex(0xE8C547), Mem = Forge.Hex(0xF2A65A), Gpu = Forge.Hex(0x9D7BFF), Ux = Forge.Hex(0x3DE8C2),
        Ai = Forge.Hex(0xC792EA);

    /// <summary>A section's colour by its key (cpu, mem, gpu, ux, ai).</summary>
    public static Color Section(string key) => key.ToLowerInvariant() switch
    {
        "cpu" => Cpu, "mem" => Mem, "gpu" => Gpu, "ux" => Ux, "ai" => Ai, _ => Ink1,
    };

    /// <summary>A section's name in sentence case.</summary>
    public static string SectionName(string key) => key.ToLowerInvariant() switch
    {
        "cpu" => "Processor", "mem" => "Memory & storage", "gpu" => "Graphics", "ux" => "Everyday use", "ai" => "AI", _ => key,
    };

    public static Color Tone(VerdictTone t) => t switch { VerdictTone.Good => Teal, VerdictTone.Attention => Amber, _ => Ink1 };

    /// <summary>The window's thermal level in words (Windows reports a level, rarely a temperature).</summary>
    public static string ThermalWord(ThermalLevel t) => t switch
    {
        ThermalLevel.Fair => "Warm", ThermalLevel.Serious => "Hot", ThermalLevel.Critical => "Very hot", _ => "Cool",
    };

    public static Color ThermalColor(ThermalLevel t) => t switch
    {
        ThermalLevel.Fair => Amber, ThermalLevel.Serious or ThermalLevel.Critical => EmberText, _ => Teal,
    };

    // ── type ──

    /// <summary>Screen title: Space Grotesk bold, 28–32.</summary>
    public static TextBlock H1(string s, double size = 32, Color? color = null)
    {
        var t = Ui.Text(s, size, color ?? Ink0, Forge.W.Bold, display: true, wrap: true);
        t.LineHeight = size * 1.15;
        t.LineStackingStrategy = LineStackingStrategy.BlockLineHeight;
        return t;
    }

    /// <summary>A big number or short value: Space Grotesk bold (scores, percentages, times).</summary>
    public static TextBlock Num(string s, double size = 22, Color? color = null, TextAlignment align = TextAlignment.Left) =>
        Ui.Text(s, size, color ?? Ink0, Forge.W.Bold, display: true, align: align);

    /// <summary>
    /// A screen title for a name of any length (Home's PC name): one line at [max], shrinking to fit down to [min]; a name still too
    /// long wraps at [min] to at most two lines, broken between words (never inside one).
    /// </summary>
    public static FrameworkElement FitTitle(string s, double max = 30, double min = 22, Color? color = null) =>
        new FitText(Ui.Text(s, max, color ?? Ink0, Forge.W.Bold, display: true)) { Max = max, Min = min };

    /// <summary>
    /// A small quiet label above something: sentence case, body font 12, the quiet ink (the design drops the all-caps mono eyebrows; a
    /// caller that gives a colour keeps it).
    /// </summary>
    public static FrameworkElement Eyebrow(string s, Color? color = null, double size = 12) =>
        Ui.Text(s, size, color ?? Ink2, Forge.W.Bold, ui: true, wrap: true);

    /// <summary>Card title: 15 bold ink0.</summary>
    public static TextBlock Title(string s, double size = 15, Color? color = null) =>
        Ui.Text(s, size, color ?? Ink0, Forge.W.Bold, display: true, wrap: true);

    /// <summary>A row's label or a plain sentence in the body font, ink0 by default, wrapping.</summary>
    public static TextBlock Label(string s, double size = 15, Color? color = null, Forge.W w = Forge.W.Medium) =>
        Ui.Text(s, size, color ?? Ink0, w, ui: true, wrap: true);

    /// <summary>Body: 15 ink1, wrapping, in the body font.</summary>
    public static TextBlock Body(string s, double size = 15, Color? color = null) =>
        Ui.Text(s, size, color ?? Ink1, Forge.W.Regular, ui: true, wrap: true);

    /// <summary>Caption: 13 (or 12) ink1, wrapping, in the body font.</summary>
    public static TextBlock Caption(string s, double size = 13, Color? color = null) =>
        Ui.Text(s, size, color ?? Ink1, Forge.W.Regular, ui: true, wrap: true);

    /// <summary>Numbers, chips and short code-like lines: JetBrains Mono.</summary>
    public static TextBlock Mono(string s, double size = 13, Color? color = null, Forge.W w = Forge.W.Regular, TextAlignment align = TextAlignment.Left) =>
        Ui.Text(s, size, color ?? Ink1, w, align: align);

    // ── surfaces ──

    /// <summary>A card: surface, radius 20, 1 px hair border, padding 16 (small tiles use radius 18).</summary>
    public static Border Card(UIElement child, double pad = 16, Color? stroke = null, Color? bg = null, double radius = 20) =>
        Ui.Box(child, bg ?? Surface, radius, pad, stroke ?? Hair);

    /// <summary>Rows separated by 1 px dividers, inside a card.</summary>
    public static Flex Rows(IEnumerable<UIElement> rows, double gap = 14)
    {
        var col = Ui.VStack(gap);
        bool first = true;
        foreach (var r in rows)
        {
            if (!first) col.Children.Add(Ui.Line(Divider));
            col.Children.Add(r);
            first = false;
        }
        return col;
    }

    /// <summary>A dot in a colour (sections, verdicts) — always beside a word.</summary>
    public static Ellipse Dot(Color c, double size = 8) =>
        new() { Width = size, Height = size, Fill = c.Brush(), VerticalAlignment = VerticalAlignment.Center };

    /// <summary>The verdict pill: a dot and the words in the tone's colour on its tint (12 %), 14 semibold, radius 16.</summary>
    public static Border Pill(string text, Color color)
    {
        var words = Ui.Text(text, 14, color, Forge.W.Bold, ui: true, wrap: true);
        var row = Ui.HStack(8, Dot(color, 8), words.Grow());
        row.Stretch = false;
        foreach (FrameworkElement e in row.Children) e.VerticalAlignment = VerticalAlignment.Center;
        var b = Ui.Box(row, color.WithAlpha(0.12), 16, 0);
        b.Padding = new Thickness(14, 6, 14, 6);
        b.HorizontalAlignment = HorizontalAlignment.Left;
        return b;
    }

    /// <summary>A small status chip: body font 12, a full-round pill; [hurts] tints it and its words amber (or the colour given), [good] mint on its tint.</summary>
    public static Border Chip(string text, Color? hurts = null)
    {
        var c = hurts ?? Ink1;
        var b = Ui.Box(Ui.Text(text, 12, c, Forge.W.Medium, ui: true), hurts?.WithAlpha(0.08), 999, 0, hurts?.WithAlpha(0.5) ?? Hair2);
        b.Padding = new Thickness(10, 3, 10, 4);
        b.Margin = new Thickness(0, 0, 6, 6);
        return b;
    }

    /// <summary>
    /// A badge in a list row (My PC's "In the rankings" / "Only on this PC"): a pill of [color] at 12 % with its words in it, or, with no colour, the quiet
    /// white-7 % pill.
    /// </summary>
    public static Border Badge(string text, Color? color = null)
    {
        var b = Ui.Box(Ui.Text(text, 12, color ?? Ink1, color != null ? Forge.W.Bold : Forge.W.Medium, ui: true),
            color?.WithAlpha(0.12) ?? Color.FromArgb(18, 255, 255, 255), 12, 0);
        b.Padding = new Thickness(10, 4, 10, 4);
        b.VerticalAlignment = VerticalAlignment.Center;
        return b;
    }

    /// <summary>Chips that wrap onto more lines.</summary>
    public static WrapPanel Chips(IEnumerable<UIElement> chips)
    {
        var w = new WrapPanel();
        foreach (var c in chips) w.Children.Add(c);
        return w;
    }

    // ── buttons ──

    private static Button Named(Button b, string name)
    {
        AutomationProperties.SetName(b, name);
        b.MinHeight = 44;
        return b;
    }

    /// <summary>
    /// Primary: mint fill, #06090B ink, at least 56 high, radius 18, 17 bold in the body font. [sub] puts a small line under the label.
    /// The label wraps rather than clips, so a larger system font grows the button.
    /// </summary>
    public static Button Primary(string label, Action onClick, string? sub = null, bool enabled = true, Color? fill = null, double height = 56)
    {
        var text = Ui.Text(label, 17, OnTeal, Forge.W.Bold, ui: true, wrap: true, align: TextAlignment.Center).Align(HorizontalAlignment.Center);
        var col = Ui.VStack(2, text);
        if (sub != null) col.Children.Add(Ui.Text(sub, 12, OnTeal.WithAlpha(0.75), Forge.W.Medium, ui: true, wrap: true, align: TextAlignment.Center).Align(HorizontalAlignment.Center));
        col.VerticalAlignment = VerticalAlignment.Center;
        var b = Ui.Button(col, onClick, fill ?? Teal, 18, 20, 8, enabled);
        b.MinHeight = height;
        return Named(b, label);
    }

    /// <summary>Secondary: at least 52 high, radius 18, a 1 px outline (white 18 %), 16 semibold ink0; [icon] goes before the label.</summary>
    public static Button Secondary(string label, Action onClick, bool enabled = true, double height = 52, Color? color = null, FrameworkElement? icon = null)
    {
        var text = Ui.Text(label, 16, color ?? Ink0, Forge.W.Bold, ui: true, wrap: true, align: TextAlignment.Center);
        FrameworkElement content = text.Align(HorizontalAlignment.Center);
        if (icon != null)
        {
            var row = Ui.HStack(8, icon, text.Grow());
            row.Stretch = false;
            row.HorizontalAlignment = HorizontalAlignment.Center;
            content = row;
        }
        var b = Ui.Button(content, onClick, Colors.Transparent, 18, 18, 8, enabled, stroke: (color?.WithAlpha(0.5)) ?? Hair2);
        b.MinHeight = height;
        return Named(b, label);
    }

    /// <summary>A small button (44 high, radius 12): a fix, a link, a card's action.</summary>
    public static Button Small(string label, Action onClick, Color? color = null, bool filled = false, bool enabled = true)
    {
        var c = color ?? Ink0;
        var b = Ui.Button(Ui.Text(label, 14, filled ? OnTeal : c, Forge.W.Bold, ui: true, align: TextAlignment.Center).Align(HorizontalAlignment.Center),
            onClick, filled ? c : c.WithAlpha(0.06), 12, 16, 6, enabled, stroke: filled ? null : c == Ink0 ? Hair2 : c.WithAlpha(0.45));
        return Named(b, label);
    }

    /// <summary>A text link button (no frame), 44 high.</summary>
    public static Button Link(string label, Action onClick, Color? color = null)
    {
        var b = Ui.Button(Ui.Text(label, 14, color ?? Teal, Forge.W.Bold, ui: true), onClick, Colors.Transparent, 10, 8, 6);
        return Named(b, label);
    }

    /// <summary>An icon-only button, 44 × 44, named for screen readers.</summary>
    public static Button Icon(string glyph, string name, Action onClick, double size = 18, Color? color = null)
    {
        var b = Ui.Button(Ui.Text(glyph, size, color ?? Ink1, Forge.W.Bold).Align(HorizontalAlignment.Center, VerticalAlignment.Center), onClick,
            Colors.Transparent, 12, 0, 0, stroke: Hair);
        b.Width = 44; b.Height = 44;
        b.ToolTip = name;
        return Named(b, name);
    }

    /// <summary>A switch of two or three options (Speed | Stays fast; a length): a card-coloured track, the chosen one mint at 16 % with mint words, each 44 high.</summary>
    public static FrameworkElement Segmented<T>(IReadOnlyList<(T value, string label)> options, T selected, Action<T> pick, double height = 44)
    {
        var row = Ui.HStack(4);
        foreach (var (value, label) in options)
        {
            bool on = EqualityComparer<T>.Default.Equals(value, selected);
            var v = value;
            var b = Ui.Button(Ui.Text(label, 15, on ? Teal : Ink1, Forge.W.Bold, ui: true, wrap: true, align: TextAlignment.Center).Align(HorizontalAlignment.Center),
                () => pick(v), on ? Teal.WithAlpha(0.16) : Colors.Transparent, 14, 12, 6);
            b.MinHeight = height;
            AutomationProperties.SetName(b, label + (on ? ", selected" : ""));
            row.Children.Add(b.Grow());
        }
        var track = Ui.Box(row, Surface, 18, 4, Hair);
        return track;
    }

    /// <summary>A filter chip: full round, hair2 border; selected teal 12 % with teal text.</summary>
    public static Button FilterChip(string label, bool on, Action pick)
    {
        var b = Ui.Button(Ui.Text(label, 13, on ? Teal : Ink1, Forge.W.Bold, ui: true), pick, on ? Teal.WithAlpha(0.12) : Colors.Transparent,
            999, 14, 6, stroke: on ? Teal.WithAlpha(0.5) : Hair2);
        b.MinHeight = 36;
        b.Margin = new Thickness(0, 0, 8, 8);
        AutomationProperties.SetName(b, label + (on ? ", selected" : ""));
        return b;
    }

    // ── layout ──

    /// <summary>The content in a centred column at most [max] wide, with the screen padding.</summary>
    public static FrameworkElement Column(UIElement content, double max = 720, double padH = 28, double padTop = 28, double padBottom = 40)
    {
        var b = new Border { Child = content, MaxWidth = max + padH * 2, Padding = new Thickness(padH, padTop, padH, padBottom), HorizontalAlignment = HorizontalAlignment.Center };
        return b;
    }

    /// <summary>A page that scrolls, its content centred.</summary>
    public static ScrollViewer Page(UIElement content, double max = 720) => Ui.Scroll(Column(content, max));

    /// <summary>A row of [children] centred on the cross axis, not stretched.</summary>
    public static Flex Row(double gap, params UIElement?[] children)
    {
        var r = Ui.HStack(gap, children);
        r.Stretch = false;
        foreach (var c in r.Children.OfType<FrameworkElement>()) if (c.VerticalAlignment == VerticalAlignment.Stretch) c.VerticalAlignment = VerticalAlignment.Center;
        return r;
    }

    /// <summary>A small labelled value tile (a card of radius 18): the label in the quiet ink, the value in Space Grotesk 22, an optional caption under it.</summary>
    public static Border Tile(string label, string value, string? caption = null, Color? valueColor = null)
    {
        var col = Ui.VStack(2, Ui.Text(label, 12, Ink2, Forge.W.Medium, ui: true, wrap: true), Num(value, 22, valueColor));
        if (caption != null) col.Children.Add(Caption(caption, 12, Ink2));
        return Card(col, 12, radius: 18).Also(b => b.Padding = new Thickness(16, 12, 16, 12));
    }

    /// <summary>
    /// A header bar for screens over the tabs: a back button (a 44 × 44 chevron, named "Back") at the left, the title in Space Grotesk 20 beside it
    /// and any actions at the right. Its row is 44 high at least and its title wraps, so a large font never clips it.
    /// </summary>
    public static FrameworkElement Header(Action onClose, string title, params UIElement[] right)
    {
        var g = new Grid { Margin = new Thickness(-8, 0, 0, 4), MinHeight = 44 };
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        g.ColumnDefinitions.Add(new ColumnDefinition());
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        var back = Ui.Button(Icons.Of(Icons.ChevronLeft, Ink0, 24, 2), onClose, Colors.Transparent, 12, 0, 0);
        back.Width = 44; back.Height = 44;
        back.ToolTip = "Back";
        Named(back, "Back");
        g.Children.Add(back);
        var t = Ui.Text(title, 20, Ink0, Forge.W.Bold, display: true, wrap: true);
        t.VerticalAlignment = VerticalAlignment.Center;
        t.Margin = new Thickness(4, 0, 12, 0);
        Grid.SetColumn(t, 1);
        g.Children.Add(t);
        var r = Row(8, right);
        r.HorizontalAlignment = HorizontalAlignment.Right;
        Grid.SetColumn(r, 2);
        g.Children.Add(r);
        return g;
    }

    /// <summary>A full-window screen over the tabs (result, stress result, setup): the background and a scrolling centred column.</summary>
    public static Grid Screen(UIElement content, double max = 720)
    {
        var g = new Grid { Background = Bg.Brush() };
        g.Children.Add(Page(content, max));
        return g;
    }

    /// <summary>A sheet's card (dialogs over everything): raised, radius 18, padding 24.</summary>
    public static FrameworkElement Sheet(UIElement content, double width)
    {
        var b = new Border
        {
            Background = Raised.Brush(), CornerRadius = new CornerRadius(18), Padding = new Thickness(24), Child = content, Width = width,
            BorderBrush = Hair.Brush(), BorderThickness = new Thickness(1),
            Effect = new System.Windows.Media.Effects.DropShadowEffect { Color = Colors.Black, BlurRadius = 48, ShadowDepth = 0, Opacity = 0.6 },
        };
        return b;
    }

    /// <summary>A short-lived sheet with a title, a text and one or two buttons.</summary>
    public static void Message(string title, string text, string ok = "OK", Action? onOk = null, string? other = null, Action? onOther = null)
    {
        Action close = () => { };
        var col = Ui.VStack(14, Title(title, 20), Body(text));
        var buttons = Ui.HStack(10);
        if (other != null) buttons.Children.Add(Secondary(other, () => { close(); onOther?.Invoke(); }, height: 48).Grow());
        buttons.Children.Add(Primary(ok, () => { close(); onOk?.Invoke(); }, height: 48).Grow());
        col.Children.Add(buttons.Pad(0, 6, 0, 0));
        close = Sheets.Show(Sheet(col, 420), dismissOnScrim: true);
    }

    /// <summary>Opens a link or a settings page with the shell; false when nothing could open it.</summary>
    public static bool Open(string uri)
    {
        try { System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(uri) { UseShellExecute = true }); return true; }
        catch (Exception) { return false; }
    }

    /// <summary>"3 days ago", "today", "yesterday", "2 weeks ago".</summary>
    public static string Relative(DateTime t, DateTime? now = null)
    {
        var n = now ?? DateTime.Now;
        int days = (int)(n.Date - t.Date).TotalDays;
        if (days <= 0)
        {
            var mins = (int)(n - t).TotalMinutes;
            return mins < 2 ? "just now" : mins < 60 ? $"{mins} minutes ago" : (int)(n - t).TotalHours == 1 ? "an hour ago" : $"{(int)(n - t).TotalHours} hours ago";
        }
        if (days == 1) return "yesterday";
        if (days < 14) return $"{days} days ago";
        if (days < 60) return $"{days / 7} weeks ago";
        return t.ToString("d MMM yyyy", System.Globalization.CultureInfo.InvariantCulture);
    }
}

/// <summary>
/// Two columns where the window is wide, one under the other where it isn't: [Left] and [Right] side by side once the panel is at least
/// [Threshold] wide (left [LeftShare] of the room), else stacked with [Gap] between.
/// </summary>
public sealed class TwoColumns : Panel
{
    public double Threshold { get; set; } = 980;
    public double Gap { get; set; } = 28;
    public double LeftShare { get; set; } = 0.5;
    public UIElement? Left { get => Children.Count > 0 ? Children[0] : null; }
    public UIElement? Right { get => Children.Count > 1 ? Children[1] : null; }

    public TwoColumns(UIElement left, UIElement right) { Children.Add(left); Children.Add(right); }

    /// <summary>True when the columns sit side by side.</summary>
    public bool Wide { get; private set; }

    protected override Size MeasureOverride(Size available)
    {
        double w = double.IsInfinity(available.Width) ? Threshold : available.Width;
        Wide = w >= Threshold;
        var (l, r) = (Children[0], Children[1]);
        if (Wide)
        {
            double lw = (w - Gap) * LeftShare, rw = w - Gap - lw;
            l.Measure(new Size(lw, double.PositiveInfinity));
            r.Measure(new Size(rw, double.PositiveInfinity));
            return new Size(w, Math.Max(l.DesiredSize.Height, r.DesiredSize.Height));
        }
        l.Measure(new Size(w, double.PositiveInfinity));
        r.Measure(new Size(w, double.PositiveInfinity));
        bool rightShows = r.Visibility != Visibility.Collapsed && r.DesiredSize.Height > 0;
        return new Size(w, l.DesiredSize.Height + (rightShows ? Gap + r.DesiredSize.Height : 0));
    }

    protected override Size ArrangeOverride(Size final)
    {
        var (l, r) = (Children[0], Children[1]);
        if (Wide)
        {
            double lw = (final.Width - Gap) * LeftShare, rw = final.Width - Gap - lw;
            l.Arrange(new Rect(0, 0, lw, l.DesiredSize.Height));
            r.Arrange(new Rect(lw + Gap, 0, rw, r.DesiredSize.Height));
        }
        else
        {
            l.Arrange(new Rect(0, 0, final.Width, l.DesiredSize.Height));
            r.Arrange(new Rect(0, l.DesiredSize.Height + Gap, final.Width, r.DesiredSize.Height));
        }
        return final;
    }
}

/// <summary><see cref="D.FitTitle"/>: the largest size from Max down to Min at which the text fits one line, else Min on two lines.</summary>
public sealed class FitText : Decorator
{
    public double Max { get; init; } = 30;
    public double Min { get; init; } = 22;
    public TextBlock Block { get; }

    public FitText(TextBlock block)
    {
        Block = block;
        block.LineStackingStrategy = LineStackingStrategy.BlockLineHeight;
        Child = block;
    }

    private void Use(double size, bool wrap)
    {
        if (Block.FontSize != size) Block.FontSize = size;
        Block.LineHeight = size * 1.08;
        Block.TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap;
        Block.TextTrimming = wrap ? TextTrimming.WordEllipsis : TextTrimming.None;
        Block.MaxHeight = wrap ? Block.LineHeight * 2 + 1 : double.PositiveInfinity;
    }

    protected override Size MeasureOverride(Size available)
    {
        if (!double.IsInfinity(available.Width))
            for (double size = Max; size >= Min; size -= 1)
            {
                Use(size, false);
                Block.Measure(new Size(double.PositiveInfinity, available.Height));
                if (Block.DesiredSize.Width <= available.Width) { Block.Measure(available); return Block.DesiredSize; }
            }
        Use(double.IsInfinity(available.Width) ? Max : Min, !double.IsInfinity(available.Width));
        Block.Measure(available);
        return Block.DesiredSize;
    }
}
