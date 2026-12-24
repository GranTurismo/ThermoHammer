using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

/// <summary>
/// SHARE CARD — "Can your PC beat this?": a run as a 1080 × 1350 PNG, drawn with WPF's 2D API (a DrawingVisual rendered by a
/// RenderTargetBitmap at 96 dpi, so one unit is one pixel), not a screenshot of the window. The phones draw the same card.
/// </summary>
public static class ShareCard
{
    public const int Width = 1080, Height = 1350;
    private const double M = 64;   // side margins
    private const double Ppd = 1;  // pixels per DIP at 96 dpi

    /// <summary>
    /// Where the cards are written (overwritten each time): the Store package's own cache folder — a real path the app that takes the
    /// share can open (the package's %LOCALAPPDATA% is redirected for this process only) — or, installed without a package,
    /// %LOCALAPPDATA%\ThermoHammer\cache\share.
    /// </summary>
    public static string Folder => folder.Value;

    private static readonly Lazy<string> folder = new(() =>
    {
        try { return Path.Combine(global::Windows.Storage.ApplicationData.Current.LocalCacheFolder.Path, "share"); }
        catch (Exception) { return Path.Combine(AppData.Dir, "cache", "share"); }   // no package identity
    });

    public static BitmapSource Render(ShowcaseRun run)
    {
        var visual = new DrawingVisual();
        using (var dc = visual.RenderOpen()) Draw(dc, run);
        var bmp = new RenderTargetBitmap(Width, Height, 96, 96, PixelFormats.Pbgra32);
        bmp.Render(visual);
        bmp.Freeze();
        return bmp;
    }

    /// <summary>Renders the card and writes it as share/thermohammer-{run|stress}-{id or time}.png; returns the bitmap and the file.</summary>
    public static (BitmapSource image, string path) Save(ShowcaseRun run)
    {
        var image = Render(run);
        Directory.CreateDirectory(Folder);
        string path = Path.Combine(Folder, ShareLinks.CardFileName(run.Stress, run.ServerId, DateTimeOffset.Now));
        var enc = new PngBitmapEncoder();
        enc.Frames.Add(BitmapFrame.Create(image));
        using (var f = File.Create(path)) enc.Save(f);
        return (image, path);
    }

    private static FormattedText T(string s, double size, Color c, Forge.W w = Forge.W.Regular, bool display = false, double maxWidth = 0, int maxLines = 0) =>
        RunArt.Text(s, size, c, w, display, Ppd, maxWidth, maxLines);

    /// <summary>
    /// The card, top to bottom: the brand and "Verified"; the model and its OS · date; the verdict pill or the server's first highlight; then
    /// the run (the score and the five section bars, or the stress headline, the curve and the tiles); at the foot the challenge and the
    /// link to the run's page.
    /// </summary>
    private static void Draw(DrawingContext dc, ShowcaseRun run)
    {
        double w = Width, right = w - M, room = w - 2 * M;
        dc.DrawRectangle(Stage.Bg.Brush(), null, new Rect(0, 0, w, Height));

        RunArt.Brand(dc, M, M, 56, Ppd);
        if (run.Verified) RunArt.Chip(dc, "Verified", Stage.Ink1, right, M + 28 - 23, 24, Ppd);

        // the model (up to two lines) and where and when it ran
        var name = T(run.Device, 68, Stage.Ink0, Forge.W.Bold, display: true, maxWidth: room, maxLines: 2);
        double y = M + 56 + 48;
        dc.DrawText(name, new Point(M, y));
        y += name.Height + 12;
        var sub = T(run.SubLine, 28, Stage.Ink2, maxWidth: room, maxLines: 1);
        dc.DrawText(sub, new Point(M, y));
        y += sub.Height + 32;

        // the foot, from the bottom up: the link, the challenge
        double linkBase = Height - M;
        RunArt.Draw(dc, T(ShareLinks.Display(run.Url), 30, Stage.Teal, Forge.W.Bold, maxWidth: room), M, linkBase);
        double challengeBase = linkBase - 60;
        RunArt.Draw(dc, T(ShareLinks.Challenge, 42, Stage.Ink0, Forge.W.Bold, display: true, maxWidth: room), M, challengeBase);
        double bottom = challengeBase - 42 - 48;

        if (run.Stress) Stress(dc, run, y, bottom);
        else Benchmark(dc, run, y, bottom);
    }

    private static void Benchmark(DrawingContext dc, ShowcaseRun run, double top, double bottom)
    {
        double room = Width - 2 * M;
        // the verdict pill (never the model's name), or else what the server found worth telling
        if (run.Pill != null) top += RunArt.Pill(dc, run.Pill, Stage.Tone(run.PillTone), M, top, 28, room, Ppd).Height + 36;
        else if (!string.IsNullOrWhiteSpace(run.Note)) top += RunArt.Pill(dc, run.Note!, Stage.Teal, M, top, 28, room, Ppd).Height + 36;

        // the score, huge, and "points" beside it (under it when the number takes the width)
        var points = T("points", 40, Stage.Ink2, Forge.W.Medium, display: true);
        var total = RunArt.Fit(ShareLinks.Points(run.Total), 210, Stage.Ink0, Forge.W.Bold, true, room, Ppd);
        double totalBase = top + total.Extent;   // digits have no descenders: the extent is their height
        double tw = RunArt.Draw(dc, total, M - 4, totalBase);
        double after = totalBase + 24;
        if (M + tw + 20 + points.Width <= Width - M) RunArt.Draw(dc, points, M + tw + 20, totalBase);
        else { RunArt.Draw(dc, points, M, totalBase + 56); after = totalBase + 70; }

        double barsTop = after + 30;
        int n = Math.Max(1, run.Sections.Count);
        double rowH = Math.Clamp((bottom - barsTop) / n, 40, 84);
        RunArt.Bars(dc, new Rect(M, barsTop, room, rowH * run.Sections.Count), run.Sections, 32, Ppd);
    }

    private static void Stress(DrawingContext dc, ShowcaseRun run, double top, double bottom)
    {
        double room = Width - 2 * M;
        var head = T(run.StressHeadline, 64, Stage.Ink0, Forge.W.Bold, display: true, maxWidth: room, maxLines: 2);
        dc.DrawText(head, new Point(M, top));
        double y = top + head.Height + 40;

        double tilesH = 150;
        var tiles = new Rect(M, bottom - tilesH, room, tilesH);
        var card = new Rect(M, y, room, Math.Max(200, tiles.Y - 32 - y));
        dc.DrawRoundedRectangle(Stage.Surface.Brush(), Stage.Hair.Pen(1.5), card, 28, 28);
        var curve = run.Curve.Select(p => (p.Seconds, p.Percent)).ToList();
        RunArt.SpeedCurve(dc, new Rect(card.X + 28, card.Y + 24, card.Width - 56, card.Height - 44), [new CurveLine(curve, Stage.Teal, run.SlowdownSec)],
            run.Minutes * 60, 2.2, Ppd);
        RunArt.Tiles(dc, tiles, run.StressTiles, 44, Ppd);
    }
}
