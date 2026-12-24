using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// THE KIT — the pieces every light screen is built from: titles, white cards on
// a soft shadow, pills, chips, buttons, segmented controls, list rows. The same
// sizes and colours as the phones' kit. Green is "good, you, go"; orange only
// heat and slowdown; everything else ink on white. Geist throughout.
// ─────────────────────────────────────────────────────────────────────────────

public static class D
{
    // ── tokens ──
    public static readonly Color Bg = Forge.Bg, Surface = Forge.Surface, Inset = Forge.Inset, Interact = Forge.Interact;
    public static readonly Color Divider = Forge.Hex(0xECEFF1);     // rows inside cards
    public static readonly Color Hair = Forge.Hairline;             // the few 1 px lines on the ground
    public static readonly Color Hair2 = Forge.Hex(0xCDD4DA);       // the empty ring of a step, a chart's centre line
    public static readonly Color SwitchOff = Forge.Hex(0x8C96A0);  // a switch that is off, its knob white
    public static readonly Color Track = Forge.Hex(0xDDE5E6);       // under a bar or a ring
    public static readonly Color Ink0 = Forge.Ink0, OnInk = Forge.Hex(0xFFFFFF), Ink1 = Forge.Ink1;
    /// <summary>The quiet text (captions, labels).</summary>
    public static readonly Color Ink2 = Forge.Ink2;
    /// <summary>Green for text and icons. A fill (bar, ring, switch) is <see cref="Mint"/>: too light for text.</summary>
    public static readonly Color Teal = Forge.Hex(0x00735A), Mint = Forge.Hex(0x0AA37D), OnTeal = Forge.Hex(0xFFFFFF);
    /// <summary>Amber is a notice. Ember is heat and slowdown only: a line or fill; its text is EmberText, on EmberTint.</summary>
    public static readonly Color Amber = Forge.Hex(0x8A5700), Ember = Forge.Hex(0xD9480F), EmberText = Forge.Hex(0xA8380A), EmberTint = Forge.Hex(0xFFEDE4),
        Ice = Forge.Hex(0x0B66A0);
    /// <summary>The Start button's three greens, the "your place" card's two, and the light behind the hero.</summary>
    public static readonly Color StartTop = Forge.Hex(0x10B58A), StartMid = Forge.Hex(0x039370), StartBottom = Forge.Hex(0x007A60),
        PlaceTop = Forge.Hex(0x008264), PlaceBottom = Forge.Hex(0x006F56), GlowMint = Forge.Hex(0x26D6A4);
    public static readonly Color Cpu = Forge.Hex(0x8A6A00), Mem = Forge.Hex(0x9A5200), Gpu = Forge.Hex(0x5B45C9), Ux = Forge.Hex(0x0B7F64),
        Ai = Forge.Hex(0x8A3FB0);

    /// <summary>A section's colour by its key (cpu, mem, gpu, ux, ai).</summary>
    public static Color Section(string key) => key.ToLowerInvariant() switch
    {
        "cpu" => Cpu, "mem" => Mem, "gpu" => Gpu, "ux" => Ux, "ai" => Ai, _ => Ink1,
    };

    /// <summary>A section's plain name.</summary>
    public static string SectionName(string key) => key.ToLowerInvariant() switch
    {
        "cpu" => "Processor", "mem" => "Memory", "gpu" => "Graphics", "ux" => "Everyday", "ai" => "AI", _ => key,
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

    /// <summary>The ground of a pill, a chip or an icon circle in a colour: 10 % of it on white (plain ink gets the grey, heat its own tint).</summary>
    public static Color Tint(Color c) => c == Ink0 || c == Ink1 || c == Ink2 ? Interact : c == Ember || c == EmberText ? EmberTint : Ramp.Lerp(Surface, c, 0.10);

    /// <summary>Contrast of two solid colours (WCAG).</summary>
    public static double Contrast(Color a, Color b)
    {
        static double L(Color c)
        {
            static double F(byte v) { double x = v / 255.0; return x <= 0.04045 ? x / 12.92 : Math.Pow((x + 0.055) / 1.055, 2.4); }
            return 0.2126 * F(c.R) + 0.7152 * F(c.G) + 0.0722 * F(c.B);
        }
        double x = L(a), y = L(b);
        return (Math.Max(x, y) + 0.05) / (Math.Min(x, y) + 0.05);
    }

    /// <summary>[c] for text: darkened just enough to read on the ground, on a card and on its own tint (a ramp colour is meant for lines and fills).</summary>
    public static Color Readable(Color c)
    {
        var o = Color.FromRgb(c.R, c.G, c.B);
        while (Contrast(o, Bg) < 4.6 || Contrast(o, Ramp.Lerp(Surface, c, 0.12)) < 4.6) o = Ramp.Lerp(o, Ink0, 0.05);
        return o;
    }

    // ── type ──

    /// <summary>Screen title: semibold, 28–32, set tight.</summary>
    public static TightText H1(string s, double size = 32, Color? color = null, TextAlignment align = TextAlignment.Left) =>
        new() { Text = s, FontSize = size, Foreground = (color ?? Ink0).Brush(), Wrap = true, TextAlignment = align, Tracking = -0.035, LineHeight = 1.14 };

    /// <summary>A big number or short value (scores, percentages, times), set tight.</summary>
    public static TightText Num(string s, double size = 22, Color? color = null, TextAlignment align = TextAlignment.Left) =>
        new() { Text = s, FontSize = size, Foreground = (color ?? Ink0).Brush(), TextAlignment = align, Tracking = size >= 26 ? -0.03 : -0.015, LineHeight = 1.18 };

    /// <summary>
    /// A name of any length as a title: one line at [max], shrinking to fit down to [min]; a name still too long wraps at [min] to at most
    /// two lines, broken between words (never inside one).
    /// </summary>
    public static FrameworkElement FitTitle(string s, double max = 30, double min = 22, Color? color = null) =>
        new FitText(Ui.Text(s, max, color ?? Ink0, Forge.W.Bold, display: true)) { Max = max, Min = min };

    /// <summary>A small quiet label above something: 14 medium in the quiet ink.</summary>
    public static TextBlock Eyebrow(string s, Color? color = null, double size = 14) =>
        Ui.Text(s, Math.Max(13, size), color ?? Ink2, Forge.W.Medium, ui: true, wrap: true);

    /// <summary>Card title: 17 semibold.</summary>
    public static TextBlock Title(string s, double size = 17, Color? color = null) =>
        Lined(Ui.Text(s, size, color ?? Ink0, Forge.W.Bold, display: true, wrap: true), 1.28);

    /// <summary>A row's label or a plain sentence, ink0 by default, wrapping.</summary>
    public static TextBlock Label(string s, double size = 15, Color? color = null, Forge.W w = Forge.W.Medium) =>
        Lined(Ui.Text(s, size, color ?? Ink0, w, ui: true, wrap: true), 1.35);

    /// <summary>Body: 15 in the secondary ink, wrapping.</summary>
    public static TextBlock Body(string s, double size = 15, Color? color = null, TextAlignment align = TextAlignment.Left) =>
        Lined(Ui.Text(s, Math.Max(14, size), color ?? Ink1, Forge.W.Regular, ui: true, wrap: true, align: align), 1.4);

    /// <summary>Caption: 14 (13 at the least), wrapping.</summary>
    public static TextBlock Caption(string s, double size = 14, Color? color = null, TextAlignment align = TextAlignment.Left) =>
        Lined(Ui.Text(s, Math.Max(13, size), color ?? Ink1, Forge.W.Regular, ui: true, wrap: true, align: align), 1.35);

    /// <summary>Numbers and short facts: their figures are all one width, so columns line up. 13 at the least.</summary>
    public static TextBlock Mono(string s, double size = 14, Color? color = null, Forge.W w = Forge.W.Medium, TextAlignment align = TextAlignment.Left) =>
        Ui.Text(s, Math.Max(13, size), color ?? Ink1, w, align: align);

    private static TextBlock Lined(TextBlock t, double height)
    {
        t.LineHeight = Math.Round(t.FontSize * height * 2) / 2;
        t.LineStackingStrategy = LineStackingStrategy.BlockLineHeight;
        return t;
    }

    // ── surfaces ──

    /// <summary>A white card on its soft shadow: radius 28, padding 20, no outline. [bg]: another ground (a quiet well: no shadow then).</summary>
    public static SoftBorder Card(UIElement child, double pad = 20, Color? stroke = null, Color? bg = null, double radius = 28) => new()
    {
        Child = child, Background = (bg ?? Surface).Brush(), CornerRadius = new CornerRadius(radius), Padding = new Thickness(pad),
        BorderBrush = stroke?.Brush(), BorderThickness = new Thickness(stroke != null ? 1 : 0), Soft = bg == null ? Soft.Card : Soft.None,
    };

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

    /// <summary>A card of rows that open something: 6 px of air, a divider between the rows.</summary>
    public static SoftBorder ListCard(params UIElement?[] rows)
    {
        var col = Ui.VStack(0);
        foreach (var r in rows)
        {
            if (r == null) continue;
            if (col.Children.Count > 0) col.Children.Add(Ui.Line(Divider).Pad(14, 0));
            col.Children.Add(r);
        }
        return Card(col, 6);
    }

    /// <summary>An icon on a tinted circle, 40 wide.</summary>
    public static Grid IconCircle(string icon, Color tint, double size = 40, double thickness = 1.8)
    {
        var g = new Grid { Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center };
        g.Children.Add(new Ellipse { Fill = Tint(tint).Brush() });
        g.Children.Add(Icons.Of(icon, tint, size * 0.55, thickness).Align(HorizontalAlignment.Center, VerticalAlignment.Center));
        return g;
    }

    /// <summary>
    /// A row that opens something: the icon on its circle, a title over one plain line, what waits at the right (a count) and a chevron.
    /// It lives in a <see cref="ListCard"/>.
    /// </summary>
    public static Button ListRow(string icon, Color tint, string title, string? sub, Action onClick, string? trailing = null, string? chevron = null, UIElement? end = null)
    {
        var words = Ui.VStack(1, Title(title, 17));
        if (sub != null) words.Children.Add(Body(sub));
        words.VerticalAlignment = VerticalAlignment.Center;
        var row = Row(14, IconCircle(icon, tint), words.Grow());
        if (trailing != null)
            row.Children.Add(Ui.Box(Mono(trailing, 14, Ink0, Forge.W.Bold), Interact, 999).Also(b => { b.Padding = new Thickness(9, 3, 9, 3); b.VerticalAlignment = VerticalAlignment.Center; }));
        if (end != null) row.Children.Add(end);
        row.Children.Add(Icons.Of(chevron ?? Icons.ChevronRight, Ink2, 18, 2));
        var b = Ui.Button(row, onClick, Colors.Transparent, 22, 14, 11);
        b.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        b.MinHeight = 68;
        AutomationProperties.SetName(b, sub == null ? title : $"{title}. {sub}");
        return b;
    }

    /// <summary>The same row when it only says something (no chevron, nothing to press); [end] is a button of its own at the right.</summary>
    public static FrameworkElement FactLine(string? icon, Color tint, string title, string? sub, UIElement? end = null, UIElement? lead = null)
    {
        var words = Ui.VStack(1, Title(title, 17));
        if (sub != null) words.Children.Add(Body(sub));
        words.VerticalAlignment = VerticalAlignment.Center;
        var row = Row(14, lead ?? (icon != null ? IconCircle(icon, tint) : null), words.Grow(), end).Pad(14, 11);
        row.MinHeight = 46;
        return row;
    }

    /// <summary>A dot in a colour (sections, verdicts) — always beside a word.</summary>
    public static Ellipse Dot(Color c, double size = 8) =>
        new() { Width = size, Height = size, Fill = c.Brush(), VerticalAlignment = VerticalAlignment.Center };

    /// <summary>The verdict pill: a dot and the words in the tone's colour on its tint, 15 semibold.</summary>
    public static Border Pill(string text, Color color)
    {
        var words = Ui.Text(text, 15, color, Forge.W.Bold, ui: true, wrap: true);
        var row = Snug(Ui.HStack(8, Dot(color, 8), words.Grow()), words, 16);
        row.Stretch = false;
        foreach (FrameworkElement e in row.Children) e.VerticalAlignment = VerticalAlignment.Center;
        var b = Ui.Box(row, Tint(color), 18, 0);
        b.Padding = new Thickness(14, 7, 14, 7);
        b.HorizontalAlignment = HorizontalAlignment.Left;
        return b;
    }

    /// <summary>[row] no wider than its growing [words] on one line and [rest] beside them; they still wrap where there is less room.</summary>
    public static T Snug<T>(T row, TextBlock words, double rest) where T : FrameworkElement
    {
        words.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
        row.MaxWidth = Math.Ceiling(words.DesiredSize.Width) + rest + 1;
        return row;
    }

    /// <summary>A small status chip: 13 on a full-round pill; [hurts] tints it and its words amber (or the colour given), else the grey.</summary>
    public static Border Chip(string text, Color? hurts = null)
    {
        var c = hurts ?? Ink1;
        var b = Ui.Box(Ui.Text(text, 13, c, Forge.W.Medium, ui: true), Tint(c), 999, 0);
        b.Padding = new Thickness(11, 5, 11, 5);
        b.Margin = new Thickness(0, 0, 6, 6);
        return b;
    }

    /// <summary>
    /// A badge in a list row (My PC's "In the rankings" / "Only on this PC"): a pill in [color]'s tint with its words in it, or, with no colour, the grey one.
    /// </summary>
    public static Border Badge(string text, Color? color = null)
    {
        var b = Ui.Box(Ui.Text(text, 14, color ?? Ink1, Forge.W.Bold, ui: true), Tint(color ?? Ink1), 999, 0);
        b.Padding = new Thickness(12, 6, 12, 6);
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
        b.MinHeight = Math.Max(44, b.MinHeight);
        return b;
    }

    /// <summary>
    /// Primary: the ink pill, white words, at least 60 high. [sub] puts a small line under the label. Disabled it is the grey pill with quiet words.
    /// The label wraps rather than clips, so a larger system font grows the button.
    /// </summary>
    public static Button Primary(string label, Action onClick, string? sub = null, bool enabled = true, double height = 60)
    {
        var text = Ui.Text(label, 18, OnInk, Forge.W.Bold, ui: true, wrap: true, align: TextAlignment.Center).Align(HorizontalAlignment.Center);
        var col = Ui.VStack(1, text);
        TextBlock? under = null;
        if (sub != null) col.Children.Add(under = Ui.Text(sub, 14, OnInk.WithAlpha(0.8), Forge.W.Medium, ui: true, wrap: true, align: TextAlignment.Center).Align(HorizontalAlignment.Center));
        col.VerticalAlignment = VerticalAlignment.Center;
        var b = Ui.Button(col, onClick, Ink0, 34, 22, 8, fade: false);
        void Colours()
        {
            b.Background = (b.IsEnabled ? Ink0 : Interact).Brush();
            text.Foreground = (b.IsEnabled ? OnInk : Ink2).Brush();
            if (under != null) under.Foreground = (b.IsEnabled ? OnInk.WithAlpha(0.8) : Ink2).Brush();
        }
        b.IsEnabledChanged += (_, _) => Colours();
        b.IsEnabled = enabled;
        b.MinHeight = sub != null ? Math.Max(68, height) : height;
        return Named(b, label);
    }

    /// <summary>Secondary: the grey pill, at least 56 high, 17 semibold; [icon] goes before the label.</summary>
    public static Button Secondary(string label, Action onClick, bool enabled = true, double height = 56, Color? color = null, FrameworkElement? icon = null)
    {
        var text = Ui.Text(label, 17, color ?? Ink0, Forge.W.Bold, ui: true, wrap: true, align: TextAlignment.Center);
        FrameworkElement content = text.Align(HorizontalAlignment.Center);
        if (icon != null)
        {
            var row = Ui.HStack(8, icon, text.Grow());
            row.Stretch = false;
            row.HorizontalAlignment = HorizontalAlignment.Center;
            content = row;
        }
        var b = Ui.Button(content, onClick, Interact, 34, 20, 8, enabled);
        b.MinHeight = height;
        return Named(b, label);
    }

    /// <summary>The quiet second action under a primary: green words, no fill, 56 high.</summary>
    public static Button Quiet(string label, Action onClick, bool enabled = true)
    {
        var b = Ui.Button(Ui.Text(label, 17, Teal, Forge.W.Bold, ui: true, wrap: true, align: TextAlignment.Center).Align(HorizontalAlignment.Center),
            onClick, Colors.Transparent, 34, 20, 8, enabled);
        b.MinHeight = 56;
        return Named(b, label);
    }

    /// <summary>A small button (44 high, full round) on its colour's tint: a fix, a link, a card's action. [filled]: white words on the colour.</summary>
    public static Button Small(string label, Action onClick, Color? color = null, bool filled = false, bool enabled = true)
    {
        var c = color ?? Ink0;
        var b = Ui.Button(Ui.Text(label, 15, filled ? OnInk : c, Forge.W.Bold, ui: true, align: TextAlignment.Center).Align(HorizontalAlignment.Center),
            onClick, filled ? c : Tint(c), 999, 18, 6, enabled);
        return Named(b, label);
    }

    /// <summary>A text link button (no frame), 44 high.</summary>
    public static Button Link(string label, Action onClick, Color? color = null)
    {
        var b = Ui.Button(Ui.Text(label, 15, color ?? Teal, Forge.W.Bold, ui: true), onClick, Colors.Transparent, 999, 10, 6);
        return Named(b, label);
    }

    /// <summary>An icon-only button on a card, 44 × 44, named for screen readers.</summary>
    public static Button Icon(string icon, string name, Action onClick, double size = 18, Color? color = null)
    {
        var b = Ui.Button(Icons.Of(icon, color ?? Ink2, size, 2).Align(HorizontalAlignment.Center, VerticalAlignment.Center), onClick, Colors.Transparent, 999, 0, 0);
        b.Width = 44; b.Height = 44;
        b.ToolTip = name;
        return Named(b, name);
    }

    /// <summary>A round white button on the ground (back, close, share), 48 wide, on a soft shadow.</summary>
    public static Button Round(string icon, string name, Action onClick)
    {
        var b = Ui.Button(Icons.Of(icon, Ink0, 22, 2).Align(HorizontalAlignment.Center, VerticalAlignment.Center), onClick, Surface, 24, 0, 0, soft: Soft.Round);
        b.Width = 48; b.Height = 48;
        b.ToolTip = name;
        return Named(b, name);
    }

    /// <summary>A switch of two or three options (Speed | Stays fast; a length): a grey track, the chosen one white on a soft shadow, each 46 high.</summary>
    public static FrameworkElement Segmented<T>(IReadOnlyList<(T value, string label)> options, T selected, Action<T> pick, double height = 46)
    {
        var row = Ui.HStack(2);
        foreach (var (value, label) in options)
        {
            bool on = EqualityComparer<T>.Default.Equals(value, selected);
            var v = value;
            var b = Ui.Button(Ui.Text(label, 16, on ? Ink0 : Ink1, on ? Forge.W.Bold : Forge.W.Medium, ui: true, wrap: true, align: TextAlignment.Center).Align(HorizontalAlignment.Center),
                () => pick(v), on ? Surface : Colors.Transparent, 23, 12, 6, soft: on ? Soft.Segment : Soft.None);
            b.MinHeight = height;
            AutomationProperties.SetName(b, label + (on ? ", selected" : ""));
            row.Children.Add(b.Grow());
        }
        return Ui.Box(row, Interact, 27, 4);
    }

    /// <summary>A filter chip, 40 high: the grey pill, or, chosen, ink with a tick and white words.</summary>
    public static Button FilterChip(string label, bool on, Action pick)
    {
        var text = Ui.Text(label, 15, on ? OnInk : Ink0, on ? Forge.W.Bold : Forge.W.Medium, ui: true);
        var b = Ui.Button(on ? Row(6, Icons.Of(Icons.Check, OnInk, 15, 2.4), text) : text, pick, on ? Ink0 : Interact, 999, 16, 6);
        b.MinHeight = 40;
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

    /// <summary>A small labelled value tile (a white card of radius 22): the label, the value at 22, an optional caption under it.</summary>
    public static Border Tile(string label, string value, string? caption = null, Color? valueColor = null)
    {
        var col = Ui.VStack(3, Ui.Text(label, 14, Ink1, Forge.W.Medium, ui: true, wrap: true), Num(value, 22, valueColor));
        if (caption != null) col.Children.Add(Caption(caption, 13));
        return Card(col, 16, radius: 22).Also(b => b.Padding = new Thickness(16, 14, 16, 14));
    }

    /// <summary>
    /// The header of a screen over the tabs: a round back button at the left, the title centred, any actions at the right. The title wraps,
    /// so a large font never clips it.
    /// </summary>
    public static FrameworkElement Header(Action onClose, string title, params UIElement[] right) => Header(Icons.Back, "Back", onClose, title, right);

    /// <summary>The same with another button at the left (a close cross).</summary>
    public static FrameworkElement Header(string icon, string name, Action onClose, string title, params UIElement[] right)
    {
        // the two sides share one width, so the title is in the middle whatever stands at the right
        var g = new Grid { Margin = new Thickness(0, 0, 0, 4), MinHeight = 48 };
        Grid.SetIsSharedSizeScope(g, true);
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto, SharedSizeGroup = "side" });
        g.ColumnDefinitions.Add(new ColumnDefinition());
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto, SharedSizeGroup = "side" });
        g.Children.Add(Round(icon, name, onClose).Align(HorizontalAlignment.Left, VerticalAlignment.Center));
        var t = Ui.Text(title, 17, Ink0, Forge.W.Bold, display: true, wrap: true, align: TextAlignment.Center);
        t.VerticalAlignment = VerticalAlignment.Center;
        t.Margin = new Thickness(12, 0, 12, 0);
        AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1);
        Grid.SetColumn(t, 1);
        g.Children.Add(t);
        var r = Row(10, right);
        r.HorizontalAlignment = HorizontalAlignment.Right;
        r.VerticalAlignment = VerticalAlignment.Center;
        Grid.SetColumn(r, 2);
        g.Children.Add(r);
        return g;
    }

    /// <summary>A full-window screen over the tabs (result, stress result, setup): the ground and a scrolling centred column.</summary>
    public static Grid Screen(UIElement content, double max = 720)
    {
        var g = new Grid { Background = Bg.Brush() };
        g.Children.Add(Page(content, max));
        return g;
    }

    /// <summary>What darkens the window behind a sheet.</summary>
    public static readonly Color Scrim = Forge.Hex(0x101418, 0.42);

    /// <summary>A sheet's card (dialogs over everything): white, radius 28, padding 24, lifted.</summary>
    public static FrameworkElement Sheet(UIElement content, double width) => new SoftBorder
    {
        Background = Surface.Brush(), CornerRadius = new CornerRadius(28), Padding = new Thickness(24), Child = content, Width = width, Soft = Soft.Lifted,
        Margin = new Thickness(40),
    };

    /// <summary>A short-lived sheet with a title, a text and one or two buttons.</summary>
    public static void Message(string title, string text, string ok = "OK", Action? onOk = null, string? other = null, Action? onOther = null)
    {
        Action close = () => { };
        var col = Ui.VStack(12, H1(title, 24), Body(text, 16));
        var first = Primary(ok, () => { close(); onOk?.Invoke(); }, height: 56);
        if (other == null) col.Children.Add(first.Pad(0, 8, 0, 0));
        // side by side when both labels are short, else one over the other so neither breaks
        else if (Math.Max(ok.Length, other.Length) <= 14)
            col.Children.Add(Ui.HStack(10, Secondary(other, () => { close(); onOther?.Invoke(); }).Grow(), first.Grow()).Pad(0, 8, 0, 0));
        else col.Children.Add(Ui.VStack(4, first, Quiet(other, () => { close(); onOther?.Invoke(); })).Pad(0, 8, 0, 0));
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
    /// <summary>Side by side, the shorter column stands in the middle of the longer one (Home); else both start at the top.</summary>
    public bool Centred { get; set; }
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

    private ScrollViewer? page;

    /// <summary>The height of the page this stands on, less its margins (and it is asked again when the window changes).</summary>
    private double ShownHeight()
    {
        for (DependencyObject? d = this; d != null && page == null; d = VisualTreeHelper.GetParent(d))
            if (d is ScrollViewer s) { page = s; s.SizeChanged += (_, _) => InvalidateArrange(); }
        return page is { ViewportHeight: > 0 } p ? Math.Max(0, p.ViewportHeight - 68) : double.PositiveInfinity;
    }

    protected override Size ArrangeOverride(Size final)
    {
        var (l, r) = (Children[0], Children[1]);
        if (Wide)
        {
            double lw = (final.Width - Gap) * LeftShare, rw = final.Width - Gap - lw;
            // in the middle of the other column, but never lower than the middle of what the window shows (a long list doesn't push Start away)
            double shown = Centred ? Math.Min(final.Height, ShownHeight()) : 0;
            double Top(UIElement e) => Math.Max(0, Math.Round((shown - e.DesiredSize.Height) / 2));
            l.Arrange(new Rect(0, Top(l), lw, l.DesiredSize.Height));
            r.Arrange(new Rect(lw + Gap, Top(r), rw, r.DesiredSize.Height));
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

/// <summary>The light behind a hero (the Start button, a score): a green glow that takes no room, centred [CentreY] from the top.</summary>
public sealed class Glow : FrameworkElement
{
    public double Radius { get; init; } = 250;
    public double CentreY { get; init; } = 130;
    public double Strength { get; init; } = 0.20;

    public Glow() { IsHitTestVisible = false; }

    protected override void OnRender(DrawingContext dc)
    {
        var b = new RadialGradientBrush();
        b.GradientStops.Add(new GradientStop(D.GlowMint.WithAlpha(Strength), 0));
        b.GradientStops.Add(new GradientStop(D.GlowMint.WithAlpha(Strength * 0.45), 0.42));
        b.GradientStops.Add(new GradientStop(D.GlowMint.WithAlpha(0), 0.68));
        b.Freeze();
        dc.DrawEllipse(b, null, new Point(ActualWidth / 2, CentreY), Radius, Radius);
    }

    /// <summary>[content] with the glow behind it.</summary>
    public static Grid Behind(UIElement content, double radius = 250, double centreY = 130, double strength = 0.20)
    {
        var g = new Grid();
        g.Children.Add(new Glow { Radius = radius, CentreY = centreY, Strength = strength });
        g.Children.Add(content);
        return g;
    }
}
