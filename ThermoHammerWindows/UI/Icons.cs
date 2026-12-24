using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// ICONS — the design's line icons, drawn as paths on a 24 × 24 grid (the
// design's own SVG paths), so they scale with their size and take any colour.
// Decoration only: the button or row around an icon carries the name for screen
// readers.
// ─────────────────────────────────────────────────────────────────────────────

public static class Icons
{
    // the phones' icons, the same SVG paths (KitIcons in the Android kit)
    public const string ChevronRight = "M9 6 l6 6 -6 6";
    public const string ChevronLeft = "M15 6 l-6 6 6 6";
    public const string ChevronDown = "M6 9 l6 6 6 -6";
    public const string ChevronUp = "M6 15 l6 -6 6 6";
    public const string Back = "M15 5 l-7 7 7 7";
    public const string Close = "M6 6 l12 12 M18 6 L6 18";
    public const string Help = "M3 12 a9 9 0 1 0 18 0 a9 9 0 1 0 -18 0 M9.6 9.2 a2.5 2.5 0 1 1 3.4 2.3 c-0.6 0.3 -1 0.8 -1 1.5 v0.6 M12 16.8 v0.2";
    public const string Share = "M12 3.5 v12 M8 7.5 l4 -4 4 4 M5 13 v6 a1.5 1.5 0 0 0 1.5 1.5 h11 A1.5 1.5 0 0 0 19 19 v-6";
    public const string Download = "M12 3.5 v11 M8 10.5 l4 4 4 -4 M5 20 h14";
    public const string Arrow = "M5 12 h14 M13 6 l6 6 -6 6";
    public const string Star = "M12 3.5 l2.6 5.3 5.9 0.9 -4.3 4.1 1 5.8 -5.2 -2.7 -5.2 2.7 1 -5.8 L3.5 9.7 l5.9 -0.9 z";
    public const string Check = "M5 12.5 l4.5 4.5 L19 7";
    public const string Alert = "M12 7 v6 M12 17 v0.2";
    public const string Info = "M12 11 v6 M12 7 v0.2";
    public const string Update = "M20 11 a8 8 0 0 0 -14.6 -4.5 M4 3.5 V7 h3.5 M4 13 a8 8 0 0 0 14.6 4.5 M20 20.5 V17 h-3.5";
    public const string Flame = "M12 3 c1 3 5 5.2 5 10.2 a5 5 0 0 1 -10 0 c0 -2.1 1 -3.6 2 -4.6 0.1 2 1 3.1 2.1 3.1 0 -3.1 -1.2 -5.1 0.9 -8.7 z";
    public const string Shield = "M12 3 l7 3 v5 c0 4.5 -3 8.4 -7 10 -4 -1.6 -7 -5.5 -7 -10 V6 z M9 12 l2.2 2.2 L15.5 10";
    public const string Thermometer = "M10 13.5 V5 a2 2 0 1 1 4 0 v8.5 a4 4 0 1 1 -4 0 z M12 9 v6";
    public const string Battery = "M4.5 7 h13 a2 2 0 0 1 2 2 v6 a2 2 0 0 1 -2 2 h-13 a2 2 0 0 1 -2 -2 v-6 a2 2 0 0 1 2 -2 z M22 11 v2 M6 12 h4";
    public const string Gauge = "M4.5 16 a8 8 0 1 1 15 0 M12 14 l3.5 -4.5 M4 19.5 h16";
    public const string Filter = "M4 7 h10 M18 7 h2 M4 17 h2 M10 17 h10 M14 7 a2 2 0 1 0 4 0 a2 2 0 1 0 -4 0 M6 17 a2 2 0 1 0 4 0 a2 2 0 1 0 -4 0";
    public const string More = "M4.6 12 a1.1 1.1 0 1 0 2.2 0 a1.1 1.1 0 1 0 -2.2 0 M10.9 12 a1.1 1.1 0 1 0 2.2 0 a1.1 1.1 0 1 0 -2.2 0 M17.2 12 a1.1 1.1 0 1 0 2.2 0 a1.1 1.1 0 1 0 -2.2 0";
    public const string Search = "M4.5 11 a6.5 6.5 0 1 0 13 0 a6.5 6.5 0 1 0 -13 0 M16 16 l4 4";
    public const string Rankings = "M5 20 V11 M12 20 V4 M19 20 v-6";
    public const string Clock = "M3.5 12 a8.5 8.5 0 1 0 17 0 a8.5 8.5 0 1 0 -17 0 M12 7.5 V12 l3 2";
    public const string Bolt = "M13 3 5 13.5 h6 L10 21 l8 -10.5 h-6 z";
    public const string Compare = "M7 7 h12 M15 3 l4 4 -4 4 M17 17 H5 M9 13 l-4 4 4 4";
    public const string List = "M8 6 h12 M8 12 h12 M8 18 h12 M4 6 h0.01 M4 12 h0.01 M4 18 h0.01";
    public const string Cloud = "M7 18 a4 4 0 0 1 -0.5 -8 6 6 0 0 1 11.5 1.5 A3.5 3.5 0 0 1 17.5 18 z M12 11 v5 M9.5 13.5 12 11 l2.5 2.5";
    public const string Sensors = "M8 6 h8 a2 2 0 0 1 2 2 v8 a2 2 0 0 1 -2 2 h-8 a2 2 0 0 1 -2 -2 v-8 a2 2 0 0 1 2 -2 z M10 3 v3 M14 3 v3 M10 18 v3 M14 18 v3 M3 10 h3 M3 14 h3 M18 10 h3 M18 14 h3";
    public const string Copy = "M10 8 h8 a2 2 0 0 1 2 2 v8 a2 2 0 0 1 -2 2 h-8 a2 2 0 0 1 -2 -2 v-8 a2 2 0 0 1 2 -2 z M16 8 V5.5 A1.5 1.5 0 0 0 14.5 4 h-9 A1.5 1.5 0 0 0 4 5.5 v9 A1.5 1.5 0 0 0 5.5 16 H8";
    public const string Present = "M5 5 h14 a2 2 0 0 1 2 2 v8 a2 2 0 0 1 -2 2 h-14 a2 2 0 0 1 -2 -2 v-8 a2 2 0 0 1 2 -2 z M8 21 h8 M12 17 v4";
    // a monitor (My PC): this app's own
    public const string Monitor = "M4.5,4.5 L19.5,4.5 Q20.5,4.5 20.5,5.5 L20.5,15 Q20.5,16 19.5,16 L4.5,16 Q3.5,16 3.5,15 L3.5,5.5 Q3.5,4.5 4.5,4.5 Z M9,20 L15,20 M12,16 L12,20";

    /// <summary>
    /// An icon [size] big: [data] is a path in a 24 × 24 grid. A line icon by default (round caps and joins, [thickness] wide in grid units);
    /// [fill] makes it a solid shape in the same colour.
    /// </summary>
    public static FrameworkElement Of(string data, Color color, double size = 20, double thickness = 1.8, bool fill = false)
    {
        var path = new System.Windows.Shapes.Path
        {
            Data = Geometry.Parse(data), Stroke = color.Brush(), StrokeThickness = thickness,
            StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round, StrokeLineJoin = PenLineJoin.Round,
            Fill = fill ? color.Brush() : null,
        };
        var canvas = new Canvas { Width = 24, Height = 24 };
        canvas.Children.Add(path);
        return new Viewbox { Width = size, Height = size, Child = canvas, VerticalAlignment = VerticalAlignment.Center, IsHitTestVisible = false };
    }
}
