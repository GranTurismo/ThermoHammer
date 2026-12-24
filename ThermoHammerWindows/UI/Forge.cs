using System.Globalization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// THERMOHAMMER FORGE — design tokens (Windows port of the phones' system)
//
//   Forge   the light ground every screen stands on: white cards, near-black ink,
//           green for "good, you, go", orange only for heat and slowdown.
//   Stage   the same names on the near-black of the live tests, Present and the
//           shared picture. Those files read Stage and RampStage, never Forge.
// ─────────────────────────────────────────────────────────────────────────────

public static class Forge
{
    public static Color Hex(uint rgb, double alpha = 1) =>
        Color.FromArgb((byte)Math.Round(alpha * 255), (byte)(rgb >> 16), (byte)(rgb >> 8), (byte)rgb);

    public static readonly Color Bg = Hex(0xF7F9FA);         // the ground
    public static readonly Color Surface = Hex(0xFFFFFF);    // cards
    public static readonly Color Inset = Hex(0xF1F4F5);      // a quiet well inside a card
    public static readonly Color Interact = Hex(0xE9EDEF);   // grey buttons, tracks, plain icon circles
    public static readonly Color Hairline = Hex(0xE6EAED);
    public static readonly Color Ink0 = Hex(0x101418);       // text
    public static readonly Color Ink1 = Hex(0x56606B);       // secondary text
    public static readonly Color Ink2 = Hex(0x626C78);       // quiet text: captions, labels, chevrons

    public static readonly Color PhaseCooldown = Hex(0x0B66A0);
    public static readonly Color PhaseCalibration = Hex(0x5B45C9);
    public static readonly Color PhaseMeasured = Hex(0x0AA37D);

    public static Color WithAlpha(this Color c, double a) => Color.FromArgb((byte)Math.Round(Math.Clamp(a, 0, 1) * c.A), c.R, c.G, c.B);

    private static readonly Dictionary<Color, SolidColorBrush> brushes = [];
    /// <summary>A frozen brush of the colour (cached).</summary>
    public static SolidColorBrush Brush(this Color c)
    {
        if (brushes.TryGetValue(c, out var b)) return b;
        b = new SolidColorBrush(c);
        b.Freeze();
        if (brushes.Count < 4096) brushes[c] = b;
        return b;
    }

    public static Pen Pen(this Color c, double width, DashStyle? dash = null, PenLineCap cap = PenLineCap.Flat)
    {
        var p = new Pen(c.Brush(), width) { StartLineCap = cap, EndLineCap = cap, DashCap = cap };
        if (dash != null) p.DashStyle = dash;
        p.Freeze();
        return p;
    }

    public static Color ThermalColor(ThermalLevel t) => t switch
    {
        ThermalLevel.Fair => Ramp.At(0.30), ThermalLevel.Serious => Ramp.At(0.62), ThermalLevel.Critical => Ramp.At(0.85), _ => Ramp.At(0.05),
    };

    public static Color AttributionColor(Attribution a) => a switch
    {
        Attribution.Thermal => D.EmberText, Attribution.Contention => D.Amber, Attribution.Unknown => D.Ink1, _ => D.Teal,
    };

    // ── typography — Geist for everything on screen; JetBrains Mono only for the numbers on the dark pictures ──

    private static readonly Uri FontBase = new("pack://application:,,,/");
    // Geist Medium and SemiBold also carry a legacy family name of their own: both ways of naming them are listed
    private static readonly FontFamily Regular = new(FontBase, "./Fonts/#Geist");
    private static readonly FontFamily MediumFamily = new(FontBase, "./Fonts/#Geist Medium, ./Fonts/#Geist");
    private static readonly FontFamily SemiBoldFamily = new(FontBase, "./Fonts/#Geist SemiBold, ./Fonts/#Geist");
    // JetBrains Mono is instances of a variable font: their weights are 400 / 436 / 558 / 800
    private static readonly FontFamily MonoFamily = new(FontBase, "./Fonts/#JetBrains Mono");
    private static readonly FontFamily MonoMediumFamily = new(FontBase, "./Fonts/#JetBrains Mono Medium, ./Fonts/#JetBrains Mono");
    private static readonly FontFamily MonoBlackFamily = new(FontBase, "./Fonts/#JetBrains Mono ExtraBold, ./Fonts/#JetBrains Mono");

    /// <summary>400, 500, 600, 700.</summary>
    public enum W { Regular, Medium, Bold, Black }

    /// <summary>Geist in the weight: every text on screen.</summary>
    public static (FontFamily, FontWeight) Face(W w = W.Regular) => w switch
    {
        W.Medium => (MediumFamily, FontWeights.Medium), W.Bold => (SemiBoldFamily, FontWeights.SemiBold), W.Black => (Regular, FontWeights.Bold),
        _ => (Regular, FontWeights.Normal),
    };

    /// <summary>JetBrains Mono: the numbers on the dark pictures (the share card, Present).</summary>
    public static (FontFamily, FontWeight) PictureMono(W w = W.Regular) => w switch
    {
        W.Medium => (MonoMediumFamily, FontWeight.FromOpenTypeWeight(436)),
        W.Bold => (MonoFamily, FontWeight.FromOpenTypeWeight(558)),
        W.Black => (MonoBlackFamily, FontWeight.FromOpenTypeWeight(800)),
        _ => (MonoFamily, FontWeights.Normal),
    };

    public static (FontFamily, FontWeight) Display(bool bold = false) => Face(bold ? W.Bold : W.Medium);

    /// <summary>The app's design unit (the phones' points) in WPF device-independent pixels.</summary>
    public const double Scale = 1.0;

    // ── text for OnRender ──

    /// <summary>The window's pixels per DIP (set by the main window as it appears and when it changes monitors).</summary>
    public static double PixelsPerDip { get; set; } = 1;

    public static FormattedText Text(string s, double size, Color color, W w = W.Regular, bool display = false)
    {
        var (family, weight) = display ? Display(w >= W.Bold) : Face(w);
        return new FormattedText(s, CultureInfo.InvariantCulture, FlowDirection.LeftToRight,
            new Typeface(family, FontStyles.Normal, weight, FontStretches.Normal), size, color.Brush(), PixelsPerDip);
    }

    /// <summary>Draws text with its anchor at (x, y): ax/ay 0 = left/top, 0.5 = centre, 1 = right/bottom.</summary>
    public static void DrawText(this DrawingContext dc, string s, double size, Color color, Point at, double ax = 0, double ay = 0,
        W w = W.Regular, bool display = false, double tracking = 0)
    {
        var t = Text(s, size, color, w, display);
        if (tracking != 0)
        {
            // letter spacing: draw glyph by glyph (labels are short)
            double total = 0;
            var parts = s.Select(ch => Text(ch.ToString(), size, color, w, display)).ToList();
            foreach (var p in parts) total += p.WidthIncludingTrailingWhitespace + tracking;
            total -= tracking;
            double x = at.X - total * ax, y = at.Y - t.Height * ay;
            foreach (var p in parts) { dc.DrawText(p, new Point(x, y)); x += p.WidthIncludingTrailingWhitespace + tracking; }
            return;
        }
        dc.DrawText(t, new Point(at.X - t.WidthIncludingTrailingWhitespace * ax, at.Y - t.Height * ay));
    }

    // ── number formatting (the phones' "1,234") ──

    /// <summary>Every grouped number on screen: <see cref="Num.Group(long, CultureInfo?)"/>.</summary>
    public static string N0(this int v) => Num.Group(v);
    public static string N0(this long v) => Num.Group(v);
    public static string N0(this double v) => Num.Group(v);
    public static string F(this double v, int d = 1) => v.ToString("F" + d, CultureInfo.InvariantCulture);
}

/// <summary>The dark stage: the live tests, Present and the shared picture. The same names as Forge and D.</summary>
public static class Stage
{
    public static readonly Color Bg = Forge.Hex(0x0A0E12), Surface = Forge.Hex(0x121820), Raised = Forge.Hex(0x18212A), Interact = Forge.Hex(0x1C2833);
    public static readonly Color Hairline = Color.FromArgb(18, 255, 255, 255), Hair = Hairline, Divider = Hairline;   // white 7 %
    public static readonly Color Hair2 = Color.FromArgb(46, 255, 255, 255);    // white 18 %
    public static readonly Color Track = Color.FromArgb(26, 255, 255, 255);    // white 10 %
    public static readonly Color Ink0 = Forge.Hex(0xF2F6F8), Ink1 = Forge.Hex(0xA3B2BB), Ink2 = Forge.Hex(0x8A9BA5);
    public static readonly Color Teal = Forge.Hex(0x3DE8C2), OnTeal = Forge.Hex(0x06090B), Amber = Forge.Hex(0xFFB545),
        Ember = Forge.Hex(0xFF8A5C), EmberText = Forge.Hex(0xFFB08A), Ice = Forge.Hex(0x5BC8FF);
    public static readonly Color StepOff = Forge.Hex(0x3A4650);                // the empty ring of a step that has not started
    public static readonly Color PhaseCooldown = Ice, PhaseCalibration = Forge.Hex(0x9D7BFF), PhaseMeasured = Teal;
    public static readonly Color Cpu = Forge.Hex(0xE8C547), Mem = Forge.Hex(0xF2A65A), Gpu = Forge.Hex(0x9D7BFF), Ux = Teal, Ai = Forge.Hex(0xC792EA);

    /// <summary>A section's bright colour by its key (cpu, mem, gpu, ux, ai).</summary>
    public static Color Section(string key) => key.ToLowerInvariant() switch
    {
        "cpu" => Cpu, "mem" => Mem, "gpu" => Gpu, "ux" => Ux, "ai" => Ai, _ => Ink1,
    };

    public static Color Tone(VerdictTone t) => t switch { VerdictTone.Good => Teal, VerdictTone.Attention => Amber, _ => Ink1 };

    public static Color ThermalColor(ThermalLevel t) => t switch
    {
        ThermalLevel.Fair => Amber, ThermalLevel.Serious or ThermalLevel.Critical => EmberText, _ => Teal,
    };
}

/// <summary>The thermal ramp on the dark stage.</summary>
public static class RampStage
{
    private static readonly (double p, Color c)[] stops =
    [
        (0.00, Forge.Hex(0x3DE8C2)), (0.25, Forge.Hex(0x9EE86A)), (0.50, Forge.Hex(0xFFB545)),
        (0.68, Forge.Hex(0xFF6A3D)), (0.85, Forge.Hex(0xFF3D5E)), (1.00, Forge.Hex(0xFFE9D6)),
    ];

    public static Color At(double t) => Ramp.On(stops, t);

    /// <summary>Delivered-capacity % (100 perfect) → ramp position.</summary>
    public static Color ForCapacity(double pct) => At(Math.Clamp((100 - pct) / 55, 0, 1));
}

/// <summary>The thermal ramp on the light ground — 0 cool green → 1 deep red. For lines, bars and fills; text in it takes <see cref="D.Readable"/>.</summary>
public static class Ramp
{
    private static readonly (double p, Color c)[] stops =
    [
        (0.00, Forge.Hex(0x0AA37D)), (0.25, Forge.Hex(0x5F9A12)), (0.50, Forge.Hex(0xC98200)),
        (0.68, Forge.Hex(0xD9480F)), (0.85, Forge.Hex(0xD11F3F)), (1.00, Forge.Hex(0x8E1230)),
    ];

    public static Color At(double t) => On(stops, t);

    internal static Color On((double p, Color c)[] stops, double t)
    {
        double c = Math.Clamp(t, 0, 1);
        for (int i = 0; i < stops.Length - 1; i++)
        {
            var (p0, c0) = stops[i];
            var (p1, c1) = stops[i + 1];
            if (c <= p1)
            {
                double f = p1 > p0 ? (c - p0) / (p1 - p0) : 0;
                return Lerp(c0, c1, f);
            }
        }
        return stops[^1].c;
    }

    /// <summary>Hue 0..1, saturation and brightness 0..1 → colour.</summary>
    public static Color FromHsv(double h, double s, double v)
    {
        double hh = h % 1 * 6, f = hh - Math.Floor(hh), p = v * (1 - s), q = v * (1 - s * f), t = v * (1 - s * (1 - f));
        var (r, g, b) = (int)hh switch { 0 => (v, t, p), 1 => (q, v, p), 2 => (p, v, t), 3 => (p, q, v), 4 => (t, p, v), _ => (v, p, q) };
        return Color.FromRgb((byte)(r * 255), (byte)(g * 255), (byte)(b * 255));
    }

    /// <summary>Delivered-capacity % (100 perfect) → ramp position.</summary>
    public static Color ForCapacity(double pct) => At(Math.Clamp((100 - pct) / 55, 0, 1));

    public static Color Lerp(Color a, Color b, double f) => Color.FromArgb(
        (byte)(a.A + (b.A - a.A) * f), (byte)(a.R + (b.R - a.R) * f), (byte)(a.G + (b.G - a.G) * f), (byte)(a.B + (b.B - a.B) * f));
}

/// <summary>
/// A row or a column with spacing, where children marked <see cref="GrowProperty"/> share the room left over — the
/// SwiftUI stacks and Spacer() the phone screens are written with.
/// </summary>
public sealed class Flex : Panel
{
    public static readonly DependencyProperty GrowProperty = DependencyProperty.RegisterAttached("Grow", typeof(double), typeof(Flex),
        new FrameworkPropertyMetadata(0.0, FrameworkPropertyMetadataOptions.AffectsParentMeasure));
    public static double GetGrow(UIElement e) => (double)e.GetValue(GrowProperty);
    public static void SetGrow(UIElement e, double v) => e.SetValue(GrowProperty, v);

    public bool Horizontal { get; set; }
    public double Spacing { get; set; }
    /// <summary>Cross-axis: children stretch (true) or keep their size and follow their own alignment.</summary>
    public bool Stretch { get; set; } = true;

    private double Main(Size s) => Horizontal ? s.Width : s.Height;
    private double Cross(Size s) => Horizontal ? s.Height : s.Width;
    private Size Make(double main, double cross) => Horizontal ? new Size(main, cross) : new Size(cross, main);

    protected override Size MeasureOverride(Size available)
    {
        double avMain = Main(available), avCross = Cross(available);
        var kids = InternalChildren.Cast<UIElement>().Where(c => c.Visibility != Visibility.Collapsed).ToList();
        double used = Math.Max(0, kids.Count - 1) * Spacing, cross = 0, grow = 0;
        foreach (var c in kids)
        {
            double g = GetGrow(c);
            if (g > 0) { grow += g; continue; }
            c.Measure(Make(double.PositiveInfinity, avCross));
            used += Main(c.DesiredSize);
            cross = Math.Max(cross, Cross(c.DesiredSize));
        }
        double left = double.IsInfinity(avMain) ? 0 : Math.Max(0, avMain - used);
        foreach (var c in kids)
        {
            double g = GetGrow(c);
            if (g <= 0) continue;
            c.Measure(Make(double.IsInfinity(avMain) ? double.PositiveInfinity : left * g / grow, avCross));
            if (double.IsInfinity(avMain)) used += Main(c.DesiredSize);
            cross = Math.Max(cross, Cross(c.DesiredSize));
        }
        double main = grow > 0 && !double.IsInfinity(avMain) ? avMain : used;
        return Make(main, cross);
    }

    protected override Size ArrangeOverride(Size final)
    {
        var kids = InternalChildren.Cast<UIElement>().Where(c => c.Visibility != Visibility.Collapsed).ToList();
        double fixedMain = Math.Max(0, kids.Count - 1) * Spacing, grow = 0;
        foreach (var c in kids)
        {
            double g = GetGrow(c);
            if (g > 0) grow += g; else fixedMain += Main(c.DesiredSize);
        }
        double left = Math.Max(0, Main(final) - fixedMain), at = 0, cross = Cross(final);
        foreach (var c in kids)
        {
            double g = GetGrow(c);
            double m = g > 0 ? left * g / grow : Main(c.DesiredSize);
            double cs = Stretch ? cross : Math.Min(cross, Cross(c.DesiredSize)), co = 0;
            if (!Stretch && c is FrameworkElement fe)
            {
                var align = Horizontal ? (fe.VerticalAlignment == VerticalAlignment.Center ? 0.5 : fe.VerticalAlignment == VerticalAlignment.Bottom ? 1 : 0)
                                       : (fe.HorizontalAlignment == HorizontalAlignment.Center ? 0.5 : fe.HorizontalAlignment == HorizontalAlignment.Right ? 1 : 0);
                co = (cross - cs) * align;
            }
            c.Arrange(Horizontal ? new Rect(at, co, m, cs) : new Rect(co, at, cs, m));
            at += m + Spacing;
        }
        return final;
    }
}

/// <summary>Small builders, so screens read like the phones' SwiftUI.</summary>
public static class Ui
{
    /// <summary>[display]: headings and big numbers (500 or 600); [ui]: running text; neither: numbers and short facts, their figures all one width so they line up.</summary>
    public static TextBlock Text(string s, double size, Color color, Forge.W w = Forge.W.Regular, bool display = false,
        bool wrap = false, TextAlignment align = TextAlignment.Left, bool ui = false)
    {
        var (family, weight) = display ? Forge.Display(w >= Forge.W.Bold) : Forge.Face(w);
        var t = new TextBlock
        {
            Text = s, FontFamily = family, FontWeight = weight, FontSize = size, Foreground = color.Brush(),
            TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, TextAlignment = align,
            TextTrimming = wrap ? TextTrimming.None : TextTrimming.CharacterEllipsis,
        };
        if (!ui && !display) System.Windows.Documents.Typography.SetNumeralAlignment(t, FontNumeralAlignment.Tabular);
        return t;
    }

    public static Flex VStack(double spacing, params UIElement?[] children) => Stack(false, spacing, children);
    public static Flex HStack(double spacing, params UIElement?[] children) => Stack(true, spacing, children);

    private static Flex Stack(bool horizontal, double spacing, UIElement?[] children)
    {
        var f = new Flex { Horizontal = horizontal, Spacing = spacing };
        foreach (var c in children) if (c != null) f.Children.Add(c);
        return f;
    }

    public static T Grow<T>(this T e, double weight = 1) where T : UIElement { Flex.SetGrow(e, weight); return e; }

    public static FrameworkElement Spacer() => new FrameworkElement().Grow();

    public static T Pad<T>(this T e, double all) where T : FrameworkElement { e.Margin = new Thickness(all); return e; }
    public static T Pad<T>(this T e, double h, double v) where T : FrameworkElement { e.Margin = new Thickness(h, v, h, v); return e; }
    public static T Pad<T>(this T e, double l, double t, double r, double b) where T : FrameworkElement { e.Margin = new Thickness(l, t, r, b); return e; }

    public static T Align<T>(this T e, HorizontalAlignment h, VerticalAlignment v = VerticalAlignment.Stretch) where T : FrameworkElement
    {
        e.HorizontalAlignment = h; e.VerticalAlignment = v; return e;
    }

    public static T Size<T>(this T e, double w = double.NaN, double h = double.NaN) where T : FrameworkElement
    {
        if (!double.IsNaN(w)) e.Width = w;
        if (!double.IsNaN(h)) e.Height = h;
        return e;
    }

    public static Border Box(UIElement child, Color? bg = null, double radius = 12, double pad = 0, Color? stroke = null, double strokeWidth = 1)
    {
        return new SoftBorder
        {
            Child = child, Background = (bg ?? Colors.Transparent).Brush(), CornerRadius = new CornerRadius(radius),
            Padding = new Thickness(pad), BorderBrush = stroke?.Brush(), BorderThickness = new Thickness(stroke != null ? strokeWidth : 0),
        };
    }

    /// <summary>
    /// A flat button: a label on a fill, a hand cursor, darker under the pointer and while pressed (lighter on a dark fill), a 2 px ring when the
    /// keyboard is on it. [soft]: the shadow it stands on. [fade]: a disabled one fades; false when it changes its colours instead.
    /// </summary>
    public static Button Button(UIElement content, Action onClick, Color bg, double radius = 8, double padH = 12, double padV = 9,
        bool enabled = true, Color? stroke = null, Soft soft = Soft.None, bool fade = true)
    {
        var b = new Button
        {
            Content = content, Background = bg.Brush(), Cursor = Cursors.Hand, IsEnabled = enabled,
            Padding = new Thickness(padH, padV, padH, padV), Template = FlatTemplate(radius, stroke, soft, fade, bg.A > 200 && 0.299 * bg.R + 0.587 * bg.G + 0.114 * bg.B < 130),
            HorizontalContentAlignment = HorizontalAlignment.Center, VerticalContentAlignment = VerticalAlignment.Center,
            FocusVisualStyle = FocusRing(radius),
        };
        b.Click += (_, _) => onClick();
        return b;
    }

    public static Button Button(string label, Action onClick, Color bg, Color fg, double size = 10, Forge.W w = Forge.W.Bold,
        double radius = 8, double padV = 9, bool enabled = true, Color? stroke = null) =>
        Button(Text(label, size, fg, w, align: TextAlignment.Center).Align(HorizontalAlignment.Center), onClick, bg, radius, 12, padV, enabled, stroke);

    private static readonly Dictionary<(double, Color), Style> rings = [];

    /// <summary>What the keyboard's focus looks like: a 2 px ring just outside the control, ink on the light screens.</summary>
    public static Style FocusRing(double radius, Color? color = null)
    {
        var key = (radius, color ?? Forge.Ink0);
        if (rings.TryGetValue(key, out var s)) return s;
        var ring = new FrameworkElementFactory(typeof(SoftBorder));
        ring.SetValue(Border.BorderBrushProperty, key.Item2.Brush());
        ring.SetValue(Border.BorderThicknessProperty, new Thickness(2));
        ring.SetValue(Border.CornerRadiusProperty, new CornerRadius(radius >= 900 ? 900 : radius + 3));
        ring.SetValue(FrameworkElement.MarginProperty, new Thickness(-3));
        ring.SetValue(UIElement.IsHitTestVisibleProperty, false);
        s = new Style(typeof(Control));
        s.Setters.Add(new Setter(Control.TemplateProperty, new ControlTemplate(typeof(Control)) { VisualTree = ring }));
        s.Seal();
        return rings[key] = s;
    }

    private static readonly Dictionary<(double, Color?, Soft, bool, bool), ControlTemplate> templates = [];

    private static ControlTemplate FlatTemplate(double radius, Color? stroke, Soft soft, bool fade, bool dark)
    {
        var key = (radius, stroke, soft, fade, dark);
        if (templates.TryGetValue(key, out var t)) return t;
        static System.Windows.Data.Binding Of(string path) => new(path) { RelativeSource = System.Windows.Data.RelativeSource.TemplatedParent };
        var border = new FrameworkElementFactory(typeof(SoftBorder), "bd");
        border.SetValue(Border.CornerRadiusProperty, new CornerRadius(radius));
        border.SetValue(SoftBorder.SoftProperty, soft);
        border.SetBinding(Border.BackgroundProperty, Of("Background"));
        if (stroke is { } s)
        {
            border.SetValue(Border.BorderBrushProperty, s.Brush());
            border.SetValue(Border.BorderThicknessProperty, new Thickness(1));
        }
        var tint = new FrameworkElementFactory(typeof(SoftBorder), "tint");
        tint.SetValue(Border.CornerRadiusProperty, new CornerRadius(radius));
        tint.SetValue(Border.BackgroundProperty, (dark ? Colors.White : Forge.Ink0).Brush());
        tint.SetValue(UIElement.OpacityProperty, 0.0);
        var content = new FrameworkElementFactory(typeof(ContentPresenter));
        content.SetBinding(FrameworkElement.MarginProperty, Of("Padding"));
        content.SetBinding(FrameworkElement.HorizontalAlignmentProperty, Of("HorizontalContentAlignment"));
        content.SetBinding(FrameworkElement.VerticalAlignmentProperty, Of("VerticalContentAlignment"));
        var grid = new FrameworkElementFactory(typeof(Grid));
        grid.AppendChild(border);
        grid.AppendChild(tint);
        grid.AppendChild(content);
        t = new ControlTemplate(typeof(Button)) { VisualTree = grid };
        void On(DependencyProperty p, bool value, DependencyProperty set, object to, string? target)
        {
            var trigger = new Trigger { Property = p, Value = value };
            trigger.Setters.Add(target == null ? new Setter(set, to) : new Setter(set, to, target));
            t.Triggers.Add(trigger);
        }
        On(UIElement.IsMouseOverProperty, true, UIElement.OpacityProperty, dark ? 0.12 : 0.04, "tint");
        On(System.Windows.Controls.Primitives.ButtonBase.IsPressedProperty, true, UIElement.OpacityProperty, dark ? 0.22 : 0.055, "tint");
        if (fade) On(UIElement.IsEnabledProperty, false, UIElement.OpacityProperty, 0.6, null);
        t.Seal();
        templates[key] = t;
        return t;
    }

    public static ScrollViewer Scroll(UIElement content, bool horizontal = false) => new()
    {
        Content = content,
        VerticalScrollBarVisibility = horizontal ? ScrollBarVisibility.Disabled : ScrollBarVisibility.Auto,
        HorizontalScrollBarVisibility = horizontal ? ScrollBarVisibility.Auto : ScrollBarVisibility.Disabled,
        Focusable = false,
        PanningMode = horizontal ? PanningMode.HorizontalOnly : PanningMode.VerticalOnly,
    };

    public static Rectangle Line(Color c, double thickness = 1, bool vertical = false)
    {
        var r = new Rectangle { Fill = c.Brush() };
        if (vertical) r.Width = thickness; else r.Height = thickness;
        return r;
    }
}

/// <summary>Uppercase spaced mono — the instrument's engraved labels (letter spacing, which TextBlock can't do).</summary>
public sealed class EngravedText : FrameworkElement
{
    private string label = "";
    public string Label { get => label; set { label = value; InvalidateMeasure(); InvalidateVisual(); } }
    private Color color = Forge.Ink2;
    public Color Color { get => color; set { color = value; InvalidateVisual(); } }
    public double Size { get; set; } = 9;
    public Forge.W Weight { get; set; } = Forge.W.Bold;
    private double Tracking => Size * 0.12;

    private double TextWidth() =>
        Label.Sum(c => Forge.Text(c.ToString(), Size, Color, Weight).WidthIncludingTrailingWhitespace + Tracking) - (Label.Length > 0 ? Tracking : 0);

    protected override Size MeasureOverride(Size availableSize) =>
        new(Math.Min(TextWidth(), double.IsInfinity(availableSize.Width) ? double.MaxValue : availableSize.Width), Forge.Text("X", Size, Color, Weight).Height);

    protected override void OnRender(DrawingContext dc) =>
        dc.DrawText(Label, Size, Color, new Point(0, 0), w: Weight, tracking: Tracking);
}
