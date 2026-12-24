using System.Globalization;
using System.Windows;
using System.Windows.Automation.Peers;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// SOFT — what the light look needs that WPF doesn't bring: the soft shadow a
// white card stands on (drawn once as a small picture and stretched, not an
// effect: an effect would blur the card's own text and cost a pass per card),
// and big titles with their letters set a little tighter.
// ─────────────────────────────────────────────────────────────────────────────

/// <summary>The shadow under something: a card, a round button, the chosen segment, a lifted panel, the green "your place" card, the Start button.</summary>
public enum Soft { None, Card, Round, Segment, Lifted, Place, Start }

public static class SoftShadow
{
    private readonly record struct Layer(double Blur, double Y, double Alpha, Color Color);

    private static Layer[] Of(Soft s) => s switch
    {
        Soft.Card => [new(2, 1, 0.05, Forge.Ink0), new(30, 10, 0.06, Forge.Ink0)],
        Soft.Round => [new(16, 5, 0.09, Forge.Ink0)],
        Soft.Segment => [new(8, 2, 0.10, Forge.Ink0)],
        Soft.Lifted => [new(34, 14, 0.13, Forge.Ink0)],
        Soft.Place => [new(28, 12, 0.22, D.StartBottom)],
        Soft.Start => [new(54, 28, 0.28, D.PlaceBottom)],
        _ => [],
    };

    /// <summary>Draws the shadow of a rounded rectangle (corner [radius]) under [r].</summary>
    public static void Draw(DrawingContext dc, Soft soft, Rect r, double radius)
    {
        if (r.Width < 2 || r.Height < 2) return;
        radius = Math.Min(radius, Math.Min(r.Width, r.Height) / 2);
        foreach (var l in Of(soft)) Draw(dc, l, new Rect(r.X, r.Y + l.Y, r.Width, r.Height), radius);
    }

    private static void Draw(DrawingContext dc, Layer l, Rect r, double radius)
    {
        int edge = (int)Math.Ceiling(l.Blur * 1.3) + 1;          // how far the blur reaches past the rectangle
        int whole = 2 * ((int)Math.Ceiling(radius) + edge) + 1;  // from this size on, the middle can stretch
        int w = Math.Min((int)Math.Round(r.Width), whole), h = Math.Min((int)Math.Round(r.Height), whole);
        var parts = Parts(w, h, radius, l, edge);
        // columns and rows of the nine pieces: the two halves, and one middle pixel stretched when there is room
        double hw = Math.Min(r.Width, w) / 2 + edge, hh = Math.Min(r.Height, h) / 2 + edge;
        double[] xs = [r.X - edge, r.X - edge + hw, r.Right + edge - hw, r.Right + edge], ys = [r.Y - edge, r.Y - edge + hh, r.Bottom + edge - hh, r.Bottom + edge];
        var g = new GuidelineSet(xs, ys);
        g.Freeze();
        dc.PushGuidelineSet(g);
        for (int j = 0; j < 3; j++)
            for (int i = 0; i < 3; i++)
            {
                double pw = xs[i + 1] - xs[i], ph = ys[j + 1] - ys[j];
                if (pw > 0.01 && ph > 0.01) dc.DrawImage(parts[j * 3 + i], new Rect(xs[i], ys[j], pw, ph));
            }
        dc.Pop();
    }

    private static readonly Dictionary<(int, int, double, Layer), BitmapSource[]> cache = [];

    private static BitmapSource[] Parts(int w, int h, double radius, Layer l, int edge)
    {
        var key = (w, h, radius, l);
        if (cache.TryGetValue(key, out var parts)) return parts;
        int W = w + 2 * edge, H = h + 2 * edge;
        var a = Blurred(W, H, w, h, Math.Min(radius, Math.Min(w, h) / 2.0), edge, l.Blur / 2);
        var px = new byte[W * H * 4];
        for (int i = 0; i < a.Length; i++)
        {
            double v = a[i] * l.Alpha;
            px[i * 4] = (byte)Math.Round(l.Color.B * v); px[i * 4 + 1] = (byte)Math.Round(l.Color.G * v);
            px[i * 4 + 2] = (byte)Math.Round(l.Color.R * v); px[i * 4 + 3] = (byte)Math.Round(255 * v);
        }
        var all = BitmapSource.Create(W, H, 96, 96, PixelFormats.Pbgra32, null, px, W * 4);
        all.Freeze();
        int[] cx = [0, W / 2, W - W / 2, W], cy = [0, H / 2, H - H / 2, H];
        parts = new BitmapSource[9];
        for (int j = 0; j < 3; j++)
            for (int i = 0; i < 3; i++)
            {
                // the middle piece is one pixel (an even size has none of its own: it borrows the pixel at the half)
                var c = new CroppedBitmap(all, new Int32Rect(Math.Min(cx[i], W - 1), Math.Min(cy[j], H - 1), Math.Max(1, cx[i + 1] - cx[i]), Math.Max(1, cy[j + 1] - cy[j])));
                c.Freeze();
                parts[j * 3 + i] = c;
            }
        if (cache.Count > 600) cache.Clear();
        return cache[key] = parts;
    }

    /// <summary>The rounded rectangle's coverage, blurred both ways (0…1).</summary>
    private static double[] Blurred(int W, int H, int w, int h, double radius, int edge, double sigma)
    {
        var a = new double[W * H];
        double hx = w / 2.0, hy = h / 2.0;
        for (int y = 0; y < H; y++)
            for (int x = 0; x < W; x++)
            {
                double qx = Math.Abs(x + 0.5 - edge - hx) - (hx - radius), qy = Math.Abs(y + 0.5 - edge - hy) - (hy - radius);
                double d = Math.Sqrt(Math.Max(qx, 0) * Math.Max(qx, 0) + Math.Max(qy, 0) * Math.Max(qy, 0)) + Math.Min(Math.Max(qx, qy), 0) - radius;
                a[y * W + x] = Math.Clamp(0.5 - d, 0, 1);
            }
        int n = Math.Max(1, (int)Math.Ceiling(sigma * 2.6));
        var k = new double[2 * n + 1];
        double sum = 0;
        for (int i = -n; i <= n; i++) sum += k[i + n] = Math.Exp(-i * i / (2 * sigma * sigma));
        var b = new double[W * H];
        for (int y = 0; y < H; y++)
            for (int x = 0; x < W; x++)
            {
                double v = 0;
                for (int i = Math.Max(-n, -x); i <= Math.Min(n, W - 1 - x); i++) v += a[y * W + x + i] * k[i + n];
                b[y * W + x] = v / sum;
            }
        for (int y = 0; y < H; y++)
            for (int x = 0; x < W; x++)
            {
                double v = 0;
                for (int i = Math.Max(-n, -y); i <= Math.Min(n, H - 1 - y); i++) v += b[(y + i) * W + x] * k[i + n];
                a[y * W + x] = v / sum;
            }
        return a;
    }
}

/// <summary>A Border that stands on a soft shadow, and whose corners fit it (a big radius makes a pill).</summary>
public class SoftBorder : Border
{
    public static readonly DependencyProperty SoftProperty = DependencyProperty.Register(nameof(Soft), typeof(Soft), typeof(SoftBorder),
        new FrameworkPropertyMetadata(Soft.None, FrameworkPropertyMetadataOptions.AffectsRender));
    public Soft Soft { get => (Soft)GetValue(SoftProperty); set => SetValue(SoftProperty, value); }

    private double wanted;   // the corner that was asked for, when the border is too small for it

    /// <summary>A corner never gets rounder than half the border: WPF would draw such a pill as an ellipse.</summary>
    protected override Size ArrangeOverride(Size final)
    {
        double most = Math.Min(final.Width, final.Height) / 2, now = CornerRadius.TopLeft;
        if (now > most) wanted = Math.Max(wanted, now);
        double fits = wanted > 0 ? Math.Min(wanted, most) : now;
        if (Math.Abs(fits - now) > 0.01) CornerRadius = new CornerRadius(fits);
        return base.ArrangeOverride(final);
    }

    protected override void OnRender(DrawingContext dc)
    {
        if (Soft != Soft.None) SoftShadow.Draw(dc, Soft, new Rect(RenderSize), CornerRadius.TopLeft);
        base.OnRender(dc);
    }
}

/// <summary>
/// A big title or number with its letters a little closer (−0.03 em), which a TextBlock can't do. Wraps between words, or stays on one line
/// ending in "…". Named for screen readers like a text.
/// </summary>
public sealed class TightText : FrameworkElement
{
    private string text = "";
    private Brush foreground = Brushes.Black;
    private double size = 32;
    private TextAlignment align;
    public string Text { get => text; set { if (text == (value ?? "")) return; text = value ?? ""; InvalidateMeasure(); InvalidateVisual(); } }
    public Brush Foreground { get => foreground; set { foreground = value; InvalidateMeasure(); InvalidateVisual(); } }
    public double FontSize { get => size; set { if (size == value) return; size = value; InvalidateMeasure(); InvalidateVisual(); } }
    public TextAlignment TextAlignment { get => align; set { align = value; InvalidateVisual(); } }
    public Forge.W Weight { get; init; } = Forge.W.Bold;
    public bool Wrap { get; init; }
    /// <summary>In em.</summary>
    public double Tracking { get; init; } = -0.03;
    /// <summary>In sizes.</summary>
    public double LineHeight { get; init; } = 1.15;
    /// <summary>0: any number of lines.</summary>
    public int MaxLines { get; set; }

    private readonly List<(List<(FormattedText glyph, double x)> glyphs, double width)> lines = [];
    private string laidOut = "";
    private double laidWidth = -1;

    private FormattedText T(string s)
    {
        var (family, weight) = Forge.Face(Weight);
        return new FormattedText(s, CultureInfo.InvariantCulture, FlowDirection.LeftToRight, new Typeface(family, FontStyles.Normal, weight, FontStretches.Normal),
            size, foreground, Forge.PixelsPerDip);
    }

    /// <summary>A word or line set tight: each glyph where the plain setting (kerning included) puts it, minus the tracking of the letters before it.</summary>
    private (List<(FormattedText, double)> glyphs, double width) Set(string s)
    {
        var o = new List<(FormattedText, double)>();
        double track = Tracking * size, x = 0;
        var chars = StringInfo.GetTextElementEnumerator(s);
        var before = new System.Text.StringBuilder();
        int n = 0;
        while (chars.MoveNext())
        {
            string c = chars.GetTextElement();
            before.Append(c);
            double end = T(before.ToString()).WidthIncludingTrailingWhitespace;
            var g = T(c);
            if (c != " ") o.Add((g, end - g.WidthIncludingTrailingWhitespace + n * track));
            n++;
            x = end + (n - 1) * track;
        }
        return (o, Math.Max(0, x));
    }

    private double Width1(string s) => s.Length == 0 ? 0 : T(s).WidthIncludingTrailingWhitespace + (new StringInfo(s).LengthInTextElements - 1) * Tracking * size;

    private void Lay(double max)
    {
        string key = $"{text}|{size}|{foreground}|{Forge.PixelsPerDip}";
        if (key == laidOut && max == laidWidth) return;
        laidOut = key; laidWidth = max;
        lines.Clear();
        var rows = new List<string>();
        foreach (var part in text.Split('\n'))
        {
            string row = "";
            foreach (var word in Wrap ? part.Split(' ') : [part])
            {
                string next = row.Length == 0 ? word : row + " " + word;
                if (row.Length > 0 && Width1(next) > max) { rows.Add(row); row = word; }
                else row = next;
            }
            rows.Add(row);
        }
        if (MaxLines > 0 && rows.Count > MaxLines) { rows[MaxLines - 1] = string.Join(" ", rows.Skip(MaxLines - 1)); rows.RemoveRange(MaxLines, rows.Count - MaxLines); }
        foreach (var r in rows)
        {
            string s = r;
            if (Width1(s) > max + 0.5)
            {
                while (s.Length > 1 && Width1(s + "…") > max) s = s[..^1];
                s = s.TrimEnd() + "…";
            }
            lines.Add(Set(s));
        }
    }

    protected override Size MeasureOverride(Size available)
    {
        Lay(available.Width);
        return new Size(Math.Min(lines.Max(l => l.width), available.Width), lines.Count * size * LineHeight);
    }

    protected override Size ArrangeOverride(Size final)
    {
        Lay(Math.Max(final.Width, laidWidth > 0 && final.Width + 0.6 >= Math.Min(laidWidth, lines.Max(l => l.width)) ? laidWidth : final.Width));
        return final;
    }

    protected override void OnRender(DrawingContext dc)
    {
        double row = size * LineHeight;
        for (int i = 0; i < lines.Count; i++)
        {
            var (glyphs, width) = lines[i];
            double x0 = align == TextAlignment.Center ? (ActualWidth - width) / 2 : align == TextAlignment.Right ? ActualWidth - width : 0;
            foreach (var (g, x) in glyphs) dc.DrawText(g, new Point(x0 + x, i * row + (row - g.Height) / 2));
        }
    }

    protected override AutomationPeer OnCreateAutomationPeer() => new Peer(this);

    private sealed class Peer(TightText owner) : FrameworkElementAutomationPeer(owner)
    {
        protected override AutomationControlType GetAutomationControlTypeCore() => AutomationControlType.Text;
        protected override string GetNameCore() => base.GetNameCore() is { Length: > 0 } named ? named : owner.Text;
        protected override string GetClassNameCore() => nameof(TightText);
    }
}
