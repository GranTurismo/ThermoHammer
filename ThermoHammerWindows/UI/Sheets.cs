using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace ThermoHammer.UI;

/// <summary>
/// The window's top layer: cards opened over everything else — the share menu, the health certificate, the speed check — from
/// wherever they're asked for (the result, the verdict, the leaderboard). Esc closes the top one.
/// </summary>
public static class Sheets
{
    private static Grid? host;
    private static readonly List<(Grid scrim, FrameworkElement content, Action? closed)> open = [];

    /// <summary>The main window's layer the sheets go into.</summary>
    public static void Attach(Grid layer) => host = layer;

    public static bool IsOpen => open.Count > 0;

    /// <summary>
    /// Shows [content] centred on a scrim and returns what closes it. [dismissOnScrim]: a click beside it closes it. Closing disposes
    /// content that is IDisposable, then calls [closed].
    /// </summary>
    public static Action Show(FrameworkElement content, bool dismissOnScrim = false, Action? closed = null)
    {
        if (host == null) return () => { };
        var scrim = new Grid { Background = Color.FromArgb(200, 0, 0, 0).Brush() };
        content.HorizontalAlignment = HorizontalAlignment.Center;
        content.VerticalAlignment = VerticalAlignment.Center;
        scrim.Children.Add(Ui.Scroll(content).Align(HorizontalAlignment.Stretch, VerticalAlignment.Center));
        void Close() => Remove(scrim);
        if (dismissOnScrim) scrim.MouseLeftButtonUp += (_, e) => { if (e.OriginalSource == scrim) Close(); };
        open.Add((scrim, content, closed));
        host.Children.Add(scrim);
        Overlays.FadeIn(content);
        return Close;
    }

    /// <summary>
    /// Shows [screen] over the whole window, on the app's background (a pushed screen: the PC check, an earlier run); returns what
    /// closes it. Esc closes it like a sheet.
    /// </summary>
    public static Action ShowScreen(FrameworkElement screen, Action? closed = null)
    {
        if (host == null) return () => { };
        var layer = new Grid { Background = D.Bg.Brush() };
        layer.Children.Add(screen);
        void Close() => Remove(layer);
        open.Add((layer, screen, closed));
        host.Children.Add(layer);
        Overlays.FadeIn(screen, 0.99);
        return Close;
    }

    /// <summary>Closes every sheet and screen (a run is starting).</summary>
    public static void CloseAll()
    {
        while (open.Count > 0) Remove(open[^1].scrim);
    }

    /// <summary>A short message with an OK.</summary>
    public static void Message(string title, string text) => D.Message(title, text);

    /// <summary>Esc: closes the top sheet; false when none is open.</summary>
    public static bool CloseTop()
    {
        if (open.Count == 0) return false;
        Remove(open[^1].scrim);
        return true;
    }

    private static void Remove(Grid scrim)
    {
        int i = open.FindIndex(o => o.scrim == scrim);
        if (i < 0) return;
        var (_, content, closed) = open[i];
        open.RemoveAt(i);
        host?.Children.Remove(scrim);
        if (content is IDisposable d) d.Dispose();
        closed?.Invoke();
    }
}
