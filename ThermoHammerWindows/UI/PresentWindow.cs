using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Threading;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

/// <summary>
/// PRESENT — a run full screen, for a camera or a reviewer: on the dark background, very large type and nothing else — the brand
/// (small), the model, the verdict pill, the score huge with "points", the five sections with plain names, the facts in small mono
/// and, for a run on the rankings, its page as a QR code and link. A stress run: "Keeps N% of its speed over M minutes", the curve
/// and the tiles. A borderless window over the whole monitor the app is on, laid out again whenever its size changes (landscape: the
/// run left, the sections or the curve right; portrait: stacked); the ✕ fades after 3 seconds and comes back when the mouse moves or a
/// button is pressed; Esc (or the mouse's back button) closes it. The display stays awake while it's open.
/// </summary>
public sealed class PresentWindow : Window
{
    private readonly Button close;
    private readonly DispatcherTimer idle = new() { Interval = TimeSpan.FromSeconds(3) };
    private Point? lastMouse;
    private bool closeShown = true;

    public static void Open(ShowcaseRun run)
    {
        try { new PresentWindow(run).Show(); }
        catch (Exception e) { Sheets.Message("Couldn't present the run", e.Message); }
    }

    private PresentWindow(ShowcaseRun run)
    {
        Title = $"ThermoHammer · {run.Device}";
        WindowStyle = WindowStyle.None;
        ResizeMode = ResizeMode.NoResize;
        ShowInTaskbar = false;
        Background = Stage.Bg.Brush();
        if (Application.Current.MainWindow is { IsLoaded: true } owner && owner != this)
        {
            Owner = owner;
            // maximized on the monitor the app is on: start inside the app's window
            WindowStartupLocation = WindowStartupLocation.Manual;
            var at = owner.WindowState == WindowState.Maximized ? owner.RestoreBounds : new Rect(owner.Left, owner.Top, owner.ActualWidth, owner.ActualHeight);
            Left = at.Left + 40; Top = at.Top + 40; Width = 640; Height = 400;
        }
        WindowState = WindowState.Maximized;

        close = Ui.Button(Icons.Of(Icons.Close, Stage.Ink1, 20, 2).Align(HorizontalAlignment.Center, VerticalAlignment.Center), Close, Stage.Raised, 24, 0, 0, stroke: Stage.Hair2).Size(48, 48);
        close.FocusVisualStyle = Ui.FocusRing(24, Stage.Ink0);
        System.Windows.Automation.AutomationProperties.SetName(close, "Close");
        close.Align(HorizontalAlignment.Right, VerticalAlignment.Top).Pad(0, 18, 18, 0);
        close.ToolTip = "Close (Esc)";
        var root = new Grid();
        root.Children.Add(new PresentView(run));
        root.Children.Add(close);
        Content = root;

        idle.Tick += (_, _) => HideClose();
        PreviewKeyDown += (_, e) => { if (e.Key is Key.Escape or Key.BrowserBack) { e.Handled = true; Close(); } else ShowClose(); };
        PreviewMouseDown += (_, e) => { if (e.ChangedButton == MouseButton.XButton1) { e.Handled = true; Close(); } else ShowClose(); };
        PreviewMouseMove += (_, e) =>
        {
            var p = e.GetPosition(this);
            if (lastMouse is { } q && Math.Abs(p.X - q.X) + Math.Abs(p.Y - q.Y) < 4) return;   // a resting mouse doesn't count
            lastMouse = p;
            ShowClose();
        };
        Loaded += (_, _) =>
        {
            Win32.SetThreadExecutionState(Win32.EsContinuous | Win32.EsDisplayRequired);
            idle.Start();
            Activate();
        };
        Closed += (_, _) =>
        {
            idle.Stop();
            // back to what a running test asked for, or to nothing
            Win32.SetThreadExecutionState(StressEngine.Shared.IsRunning || BenchmarkEngine.Shared.IsRunning
                ? Win32.EsContinuous | Win32.EsSystemRequired | Win32.EsDisplayRequired : Win32.EsContinuous);
            Owner?.Activate();
        };
    }

    private void ShowClose()
    {
        idle.Stop();
        idle.Start();
        if (closeShown) return;
        closeShown = true;
        close.IsHitTestVisible = true;
        Cursor = null;
        close.BeginAnimation(OpacityProperty, new DoubleAnimation(1, TimeSpan.FromMilliseconds(180)));
    }

    private void HideClose()
    {
        idle.Stop();
        if (!closeShown) return;
        closeShown = false;
        close.IsHitTestVisible = false;
        Cursor = Cursors.None;   // nothing but the run on screen while it's filmed
        close.BeginAnimation(OpacityProperty, new DoubleAnimation(0, TimeSpan.FromMilliseconds(600)));
    }

    /// <summary>The run at presentation size, drawn for whatever size the window is.</summary>
    private sealed class PresentView(ShowcaseRun run) : FrameworkElement
    {
        protected override void OnRenderSizeChanged(SizeChangedInfo info)
        {
            base.OnRenderSizeChanged(info);
            InvalidateVisual();
        }

        private static double Ppd => Forge.PixelsPerDip;

        private static FormattedText T(string s, double size, Color c, Forge.W w = Forge.W.Regular, bool display = false, double maxWidth = 0, int maxLines = 0) =>
            RunArt.Text(s, size, c, w, display, Ppd, maxWidth, maxLines);

        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight;
            if (w < 50 || h < 50) return;
            double u = Math.Min(w, h), pad = Math.Max(28, u * 0.06);
            dc.DrawRectangle(Stage.Bg.Brush(), null, new Rect(0, 0, w, h));
            bool wide = w >= h * 1.2;

            // the brand, small, top left (the ✕ has the top right)
            double brand = Math.Clamp(u * 0.045, 22, 64);
            RunArt.Brand(dc, pad, pad * 0.8, brand, Ppd);
            double top = pad * 0.8 + brand + u * 0.05;

            // the foot: the facts in small mono; for a run on the rankings, its page as a QR code with the link beside it
            double factSize = Math.Clamp(u * 0.022, 12, 30);
            double qr = run.ServerId != null ? Math.Clamp(u * 0.15, 72, 220) : 0;
            double footH = Math.Max(qr, factSize * 1.6);
            var foot = new Rect(pad, h - pad * 0.8 - footH, w - 2 * pad, footH);
            Foot(dc, foot, qr, factSize);

            var body = new Rect(pad, top, w - 2 * pad, Math.Max(40, foot.Y - u * 0.05 - top));
            if (run.Stress) Stress(dc, body, u, wide);
            else Benchmark(dc, body, u, wide);
        }

        private void Foot(DrawingContext dc, Rect foot, double qr, double factSize)
        {
            double textX = foot.X;
            if (qr > 0 && RunArt.Qr(dc, run.Url, new Rect(foot.X, foot.Bottom - qr, qr, qr), Ppd)) textX += qr + factSize * 1.5;
            var facts = T(run.Facts, factSize, Stage.Ink2, maxWidth: foot.Right - textX, maxLines: 2);
            if (qr > 0)
            {
                var link = T(ShareLinks.Display(run.Url), factSize, Stage.Teal, Forge.W.Bold, maxWidth: foot.Right - textX, maxLines: 1);
                dc.DrawText(link, new Point(textX, foot.Bottom - facts.Height - link.Height - factSize * 0.4));
            }
            dc.DrawText(facts, new Point(textX, foot.Bottom - facts.Height));
        }

        /// <summary>The model, the verdict pill, the score with "points" in [col]; returns where it ends.</summary>
        private double Heading(DrawingContext dc, Rect col, double u, string? pill, Color pillColor, bool score)
        {
            double nameSize = Math.Clamp(u * 0.07, 26, 120);
            var name = T(run.Device, nameSize, Stage.Ink0, Forge.W.Bold, display: true, maxWidth: col.Width, maxLines: 2);
            dc.DrawText(name, new Point(col.X, col.Y));
            double y = col.Y + name.Height + nameSize * 0.3;
            if (pill != null)
                y += RunArt.Pill(dc, pill, pillColor, col.X, y, Math.Clamp(u * 0.026, 13, 40), col.Width, Ppd).Height + nameSize * 0.45;
            if (!score) return y;
            var points = T("points", Math.Clamp(u * 0.04, 16, 64), Stage.Ink2, Forge.W.Medium, display: true);
            double room = col.Width - points.Width - u * 0.03;
            var total = RunArt.Fit(ShareLinks.Points(run.Total), Math.Min(u * 0.24, Math.Max(40, col.Bottom - y)), Stage.Ink0, Forge.W.Bold, true, room, Ppd);
            double baseline = y + total.Extent;
            double tw = RunArt.Draw(dc, total, col.X - total.Height * 0.02, baseline);
            RunArt.Draw(dc, points, col.X + tw + u * 0.02, baseline);
            return baseline + u * 0.04;
        }

        private void Benchmark(DrawingContext dc, Rect area, double u, bool wide)
        {
            var left = wide ? new Rect(area.X, area.Y, area.Width * 0.5, area.Height) : area;
            double end = Heading(dc, left, u, run.Pill, Stage.Tone(run.PillTone), score: true);
            var bars = wide ? new Rect(area.X + area.Width * 0.56, area.Y, area.Width * 0.44, area.Height)
                : new Rect(area.X, end + u * 0.02, area.Width, Math.Max(40, area.Bottom - end - u * 0.02));
            int n = Math.Max(1, run.Sections.Count);
            double rowH = Math.Min(bars.Height / n, u * 0.12);
            var rows = new Rect(bars.X, wide ? bars.Y + (bars.Height - rowH * n) / 2 : bars.Y, bars.Width, rowH * n);
            RunArt.Bars(dc, rows, run.Sections, Math.Clamp(rowH * 0.32, 12, 48), Ppd);
        }

        private void Stress(DrawingContext dc, Rect area, double u, bool wide)
        {
            var left = wide ? new Rect(area.X, area.Y, area.Width * 0.38, area.Height) : area;
            double y = Heading(dc, left, u, null, Stage.Teal, score: false);
            double headSize = Math.Clamp(u * 0.05, 22, 90);
            var head = T(run.StressHeadline, headSize, Stage.Ink0, Forge.W.Bold, display: true, maxWidth: left.Width, maxLines: 3);
            dc.DrawText(head, new Point(left.X, y));
            y += head.Height + u * 0.04;
            double tileSize = Math.Clamp(u * 0.04, 16, 56), tileH = tileSize * 3.4;
            Rect chart, tiles;
            if (wide)
            {
                tiles = new Rect(left.X, Math.Min(y, left.Bottom - tileH), left.Width, tileH);
                chart = new Rect(area.X + area.Width * 0.43, area.Y, area.Width * 0.57, area.Height);
            }
            else
            {
                tiles = new Rect(area.X, area.Bottom - tileH, area.Width, tileH);
                chart = new Rect(area.X, y, area.Width, Math.Max(60, tiles.Y - u * 0.04 - y));
            }
            double r = u * 0.025;
            dc.DrawRoundedRectangle(Stage.Surface.Brush(), Stage.Hair.Pen(1), chart, r, r);
            double scale = Math.Clamp(u / 560, 1, 3);
            var curve = run.Curve.Select(p => (p.Seconds, p.Percent)).ToList();
            RunArt.SpeedCurve(dc, new Rect(chart.X + 14 * scale, chart.Y + 12 * scale, chart.Width - 28 * scale, chart.Height - 22 * scale),
                [new CurveLine(curve, Stage.Teal, run.SlowdownSec)], run.Minutes * 60, scale, Ppd);
            RunArt.Tiles(dc, tiles, run.StressTiles, tileSize, Ppd);
        }
    }
}
