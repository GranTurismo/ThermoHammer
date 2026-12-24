using System.Text;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using ThermoHammer.Engine;
using Windows.ApplicationModel.DataTransfer;
using Windows.Storage;
using Windows.Storage.Streams;

namespace ThermoHammer.UI;

/// <summary>
/// SHARE — a small menu for a run's card and its link: SHARE… opens Windows' share sheet (DataTransferManager, through the interop
/// for desktop windows: IDataTransferManagerInterop.ShowShareUIForWindow) with the PNG as a file; SAVE IMAGE…, COPY IMAGE and COPY
/// LINK work without it (pasting into a chat or a document is how a PC shares most often, and the share sheet can fail without a
/// word on an unpackaged desktop app). CSV files are saved with the usual Save dialog.
/// </summary>
public static class ShareSheet
{
    private sealed record Pending(string Text, string Url, bool LinkOnly, StorageFile? File);

    private static DataTransferManager? manager;
    private static Pending? pending;

    /// <summary>The run's share card and text (the link in it): the menu with SHARE…, SAVE IMAGE…, COPY IMAGE, COPY LINK. [text]: other words
    /// for the same card and link (SEND IT BACK after a duel).</summary>
    public static void Run(ShowcaseRun run, string? text = null)
    {
        BitmapSource image;
        string path;
        try { (image, path) = ShareCard.Save(run); }
        catch (Exception e) { Sheets.Message("Couldn't make the image", e.Message); return; }
        if (run.Mine) AppTelemetry.LogResultShared(run.Stress ? "stress" : "benchmark", run.ServerId != null);
        Menu(text ?? run.Text, run.Url, image, path);
    }

    /// <summary>A link with its text (the health certificate): the menu with SHARE… and COPY LINK.</summary>
    public static void Link(string text, string url)
    {
        AppTelemetry.LogResultShared("certificate", true);
        Menu(text, url, null, null);
    }

    /// <summary>Windows' share sheet for the main window; false when it can't be shown (the menu says so).</summary>
    private static async Task<bool> SystemShare(string text, string url, string? imagePath, bool linkOnly)
    {
        try
        {
            var hwnd = new WindowInteropHelper(Application.Current.MainWindow).Handle;
            if (hwnd == IntPtr.Zero) return false;
            var file = imagePath != null ? await StorageFile.GetFileFromPathAsync(imagePath) : null;
            if (manager == null)
            {
                manager = DataTransferManagerInterop.GetForWindow(hwnd);
                manager.DataRequested += OnDataRequested;
            }
            pending = new Pending(text, url, linkOnly, file);
            DataTransferManagerInterop.ShowShareUIForWindow(hwnd);
            return true;
        }
        catch (Exception) { return false; }
    }

    /// <summary>What the chosen app gets: a title, the text (with the link), the link itself for a link, the PNG as a file and as a bitmap.</summary>
    private static void OnDataRequested(DataTransferManager sender, DataRequestedEventArgs args)
    {
        if (pending is not { } p) return;
        try
        {
            var data = args.Request.Data;
            data.Properties.Title = "ThermoHammer";
            data.Properties.Description = p.Text;
            data.SetText(p.Text);
            if (p.LinkOnly && Uri.TryCreate(p.Url, UriKind.Absolute, out var uri)) data.SetWebLink(uri);
            if (p.File is { } file)
            {
                data.SetStorageItems(new IStorageItem[] { file });
                data.SetBitmap(RandomAccessStreamReference.CreateFromFile(file));
            }
        }
        catch (Exception e) { args.Request.FailWithDisplayText(e.Message); }
    }

    /// <summary>The share menu: SHARE… (Windows' share sheet) first, then SAVE IMAGE… / COPY IMAGE (with an image) and COPY LINK.</summary>
    private static void Menu(string text, string url, BitmapSource? image, string? imagePath)
    {
        var status = D.Label("", 15, D.Teal);
        status.TextAlignment = TextAlignment.Center;
        status.Visibility = Visibility.Collapsed;   // no gap in the menu until there is something to say
        void Say(string words, Color color) { status.Foreground = color.Brush(); status.Text = words; status.Visibility = words.Length > 0 ? Visibility.Visible : Visibility.Collapsed; }
        void Done(string what) => Say(what, D.Teal);
        void Failed(string why) => Say(why, D.EmberText);
        FrameworkElement Item(string label, Action act, bool primary = false)
        {
            void Run() { try { act(); } catch (Exception e) { Failed(e.Message); } }
            return primary ? D.Primary(label, Run) : D.Secondary(label, Run);
        }
        var col = Ui.VStack(10,
            D.H1("Share", 24),
            D.Body(text));
        // the picture itself, small, so it is clear what is being shared
        if (image != null)
            col.Children.Add(new System.Windows.Controls.Border
            {
                Background = new ImageBrush(image) { Stretch = Stretch.Uniform }, CornerRadius = new CornerRadius(18), Height = 200, Width = 200.0 * image.PixelWidth / image.PixelHeight,
                HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 4, 0, 6),
            });
        col.Children.Add(Item("Share…", async () =>
        {
            Say("", D.Teal);
            if (!await SystemShare(text, url, imagePath, linkOnly: image == null))
                Failed("Windows couldn't open the share panel. Use one of the options below.");
        }, primary: true));
        if (image != null && imagePath != null)
        {
            col.Children.Add(Item("Save image…", () =>
            {
                var dlg = new Microsoft.Win32.SaveFileDialog
                {
                    FileName = Path.GetFileName(imagePath), DefaultExt = ".png", AddExtension = true, Filter = "PNG image (*.png)|*.png",
                };
                if (dlg.ShowDialog(Application.Current.MainWindow) != true) return;
                File.Copy(imagePath, dlg.FileName, true);
                Done("Saved");
            }));
            col.Children.Add(Item("Copy image", () => { System.Windows.Clipboard.SetImage(image); Done("Image copied"); }));
        }
        col.Children.Add(Item("Copy link", () => { System.Windows.Clipboard.SetText(url); Done("Link copied"); }));
        col.Children.Add(status);
        Action close = () => { };
        col.Children.Add(D.Quiet("Close", () => close()));
        close = Sheets.Show(Overlays.Card(col, 420), dismissOnScrim: true);
    }

    /// <summary>EXPORT CSV: the Save dialog, then the file as UTF-8 (no byte-order mark).</summary>
    public static void SaveCsv(string fileName, string csv)
    {
        try
        {
            var dlg = new Microsoft.Win32.SaveFileDialog { FileName = fileName, DefaultExt = ".csv", AddExtension = true, Filter = "CSV file (*.csv)|*.csv" };
            if (dlg.ShowDialog(Application.Current.MainWindow) != true) return;
            File.WriteAllText(dlg.FileName, csv, new UTF8Encoding(false));
        }
        catch (Exception e) { Sheets.Message("Couldn't save the file", e.Message); }
    }
}
