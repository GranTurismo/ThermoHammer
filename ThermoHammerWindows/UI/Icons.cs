using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// ICONS — the simpler design's line icons, drawn as paths on a 24 × 24 grid (the
// design's own SVG paths), so they scale with their size and take any colour.
// Decoration only: the button or row around an icon carries the name for screen
// readers.
// ─────────────────────────────────────────────────────────────────────────────

public static class Icons
{
    public const string Play = "M8,5 L19.5,12 L8,19 Z";
    public const string Flame = "M12,3 C13,6 17,8.2 17,13.2 A5,5 0 0 1 7,13.2 C7,11.1 8,9.6 9,8.6 C9.1,10.6 10,11.7 11.1,11.7 C11.1,8.6 9.9,6.6 12,3 Z";
    public const string ChevronRight = "M9,6 L15,12 L9,18";
    public const string ChevronLeft = "M15,6 L9,12 L15,18";
    public const string ChevronDown = "M6,9 L12,15 L18,9";
    public const string ChevronUp = "M6,15 L12,9 L18,15";
    public const string Check = "M5,12.5 L9.5,17 L19,7.5";
    public const string CircleCheck = "M21,12 A9,9 0 1 1 3,12 A9,9 0 1 1 21,12 Z M8,12.5 L11,15.5 L16,9.5";
    public const string Share = "M12,15 L12,4 M8,7.5 L12,3.5 L16,7.5 M5,12 L5,18.5 Q5,20 6.5,20 L17.5,20 Q19,20 19,18.5 L19,12";
    // the tabs: a gauge (Test), bars (Rankings), a monitor (My PC)
    public const string Gauge = "M4.5,16 A8,8 0 1 1 19.5,16 M12,14 L15.5,9.5 M4,19.5 L20,19.5";
    public const string Bars = "M5,20 L5,11 M12,20 L12,4 M19,20 L19,14";
    public const string Monitor = "M4.5,4.5 L19.5,4.5 Q20.5,4.5 20.5,5.5 L20.5,15 Q20.5,16 19.5,16 L4.5,16 Q3.5,16 3.5,15 L3.5,5.5 Q3.5,4.5 4.5,4.5 Z M9,20 L15,20 M12,16 L12,20";
    public const string Filter = "M4,6 L20,6 M7,12 L17,12 M10,18 L14,18";

    /// <summary>
    /// An icon [size] big: [data] is a path in a 24 × 24 grid. A line icon by default (round caps and joins, [thickness] wide in grid units);
    /// [fill] makes it a solid shape in the same colour.
    /// </summary>
    public static FrameworkElement Of(string data, Color color, double size = 20, double thickness = 1.9, bool fill = false)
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
