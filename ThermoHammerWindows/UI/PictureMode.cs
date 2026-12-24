using System.Reflection;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using ThermoHammer.Engine;
using ThermoHammer.UI;

namespace ThermoHammer;

// ─────────────────────────────────────────────────────────────────────────────
// PICTURES (a developer's check, README "Checks"): `--screenshot <folder> --pictures all`
// (or `--pictures home,result-below`) draws the app's screens with made-up runs, saves each as
// <folder>\<name>.png and quits. It needs both switches, so nothing in the app leads here, and
// with `--screenshot` a start counts as unattended: nothing is sent to the rankings and nothing
// is measured by analytics. The made-up runs live in memory only — no file of this PC's own
// history is written — and the app believes it is offline, except for the pictures of the
// rankings, which read the public list. Every text on a picture is measured against the pixels
// behind it: one under 4.5:1 (3:1 for big words, 24 and up), or one
// cut off by its place, is printed as a FAULT. Disabled buttons are not measured.
// ─────────────────────────────────────────────────────────────────────────────

public partial class MainWindow
{
    private sealed record Shot(string Name, double Width, double Height, Action Show, double Wait = 0.7, bool Online = false);

    private async Task Pictures(string folder, string which)
    {
        System.IO.Directory.CreateDirectory(folder);
        // the page is given the size a picture asks for, whatever the screen's
        var canvas = new Canvas();
        Content = null;
        canvas.Children.Add(Root);
        Content = canvas;
        FillStores();
        foreach (var s in Shots().Where(s => which == "all" || which.Split(',').Contains(s.Name)))
        {
            try
            {
                Clear();
                Connected(s.Online);
                Root.Width = s.Width; Root.Height = s.Height;
                s.Show();
                await Task.Delay(TimeSpan.FromSeconds(s.Wait));
                Root.UpdateLayout();
                var bmp = Save(Root, s.Width, s.Height, System.IO.Path.Combine(folder, s.Name + ".png"));
                Console.WriteLine($"picture {s.Name}: {CheckTexts(bmp, s.Name)} texts");
            }
            catch (Exception e) { Console.WriteLine($"picture {s.Name} FAILED: {e}"); }
        }
        Application.Current.Shutdown();
    }

    private const double PictureScale = 1.5;

    /// <summary>Measures every text that shows: its colour against the most common colour behind it, and whether its place cuts it. Returns how many.</summary>
    private int CheckTexts(RenderTargetBitmap bmp, string shot)
    {
        int stride = bmp.PixelWidth * 4, n = 0;
        var px = new byte[stride * bmp.PixelHeight];
        bmp.CopyPixels(px, stride, 0);
        void Visit(DependencyObject o, double opacity)
        {
            if (o is UIElement u) { if (!u.IsVisible || !u.IsEnabled) return; opacity *= u.Opacity; }
            var (text, ink) = o switch
            {
                TextBlock t => (t.Text.Length > 0 ? t.Text : new System.Windows.Documents.TextRange(t.ContentStart, t.ContentEnd).Text, t.Foreground),
                TightText t => (t.Text, t.Foreground),
                _ => ("", null),
            };
            if (o is FrameworkElement e && text.Trim().Length > 0 && ink is SolidColorBrush brush && e.ActualWidth > 0)
            {
                var r = e.TransformToAncestor(Root).TransformBounds(new Rect(0, 0, e.ActualWidth, e.ActualHeight));
                // only what is on top at its middle: not under a sheet, not scrolled away
                var hit = VisualTreeHelper.HitTest(Root, new Point(r.X + r.Width / 2, r.Y + r.Height / 2))?.VisualHit;
                bool onTop = hit != null && (hit == e || e.IsAncestorOf(hit) || (hit as Visual)?.IsAncestorOf(e) == true);
                if (onTop && new Rect(0, 0, Root.Width, Root.Height).Contains(r))
                {
                    n++;
                    var seen = new Dictionary<int, int>();
                    for (int y = (int)(r.Top * PictureScale); y < (int)(r.Bottom * PictureScale) && y < bmp.PixelHeight; y++)
                        for (int x = (int)(r.Left * PictureScale); x < (int)(r.Right * PictureScale) && x < bmp.PixelWidth; x++)
                        {
                            int i = y * stride + x * 4, c = px[i + 2] << 16 | px[i + 1] << 8 | px[i];
                            seen[c] = seen.GetValueOrDefault(c) + 1;
                        }
                    // a big number covers most of its own place: its ground is the most common colour that is not the ink
                    int inkKey = brush.Color.R << 16 | brush.Color.G << 8 | brush.Color.B;
                    if (seen.Count > 1 && seen.GetValueOrDefault(inkKey) < seen.Values.Sum() * 0.9) seen.Remove(inkKey);
                    int g = seen.MaxBy(p => p.Value).Key;
                    var ground = Color.FromRgb((byte)(g >> 16), (byte)(g >> 8), (byte)g);
                    double contrast = D.Contrast(Ramp.Lerp(ground, Color.FromRgb(brush.Color.R, brush.Color.G, brush.Color.B), opacity * brush.Color.A / 255.0), ground);
                    double size = e is TextBlock tb ? tb.FontSize : ((TightText)e).FontSize;
                    if (contrast < (size >= 24 ? 3 : 4.5)) Console.WriteLine($"FAULT {shot}: {contrast:0.0}:1, {brush.Color} on {ground}: {text}");
                    if (System.Windows.Controls.Primitives.LayoutInformation.GetLayoutClip(e) is { } clip && (clip.Bounds.Width < e.ActualWidth - 1 || clip.Bounds.Height < e.ActualHeight - 1))
                        Console.WriteLine($"FAULT {shot}: cut off to {clip.Bounds.Width:0}x{clip.Bounds.Height:0} of {e.ActualWidth:0}x{e.ActualHeight:0}: {text}");
                }
            }
            for (int i = 0; i < VisualTreeHelper.GetChildrenCount(o); i++) Visit(VisualTreeHelper.GetChild(o, i), opacity);
        }
        Visit(Root, 1);
        return n;
    }

    private static RenderTargetBitmap Save(Visual v, double w, double h, string file)
    {
        const double scale = PictureScale;
        var bmp = new RenderTargetBitmap((int)(w * scale), (int)(h * scale), 96 * scale, 96 * scale, PixelFormats.Pbgra32);
        bmp.Render(v);
        var enc = new PngBitmapEncoder();
        enc.Frames.Add(BitmapFrame.Create(bmp));
        using var f = System.IO.File.Create(file);
        enc.Save(f);
        return bmp;
    }

    private void Clear()
    {
        Sheets.CloseAll();
        CloseOverlay();
        showPreflight = false;
        (stressLive.Parent as Panel)?.Children.Remove(stressLive);
        if (myPc != null) Set(myPc, "history", false);
        stageLayer.Children.Clear(); welcomeLayer.Children.Clear(); quitLayer.Children.Clear();
        ModelStats(120);
        ShowTab(0);
    }

    private List<Shot> Shots()
    {
        const double w = 1180, narrow = 1000;
        void Result(BenchmarkResult r, BenchmarkRecord rec, Action<BenchmarkResultView>? more = null)
        {
            var v = new BenchmarkResultView(r, rec, () => { }, () => { }, () => { });
            more?.Invoke(v);
            if (more != null) Call(v, "Render");
            stageLayer.Children.Add(v);
        }
        BenchmarkRecord Mine(int serverId = 2210) => SampleRecord(1.02, 0, serverId);
        void Heat(double end, Action<VerdictOverlay>? more = null, int flags = 0, bool cool = false)
        {
            var (sc, stamps) = SampleHeat(end, flags);
            var v = new VerdictOverlay(sc, true, () => Task.CompletedTask, () => { }, () => { }, () => { }, () => { }, cool ? () => { } : null, stamps, 5, "all cores", () => { }, () => { });
            ShowOverlay(v);
            more?.Invoke(v);
        }
        void Speed(string method, params object?[] args)
        {
            SpeedCheckView.Open();
            Root.UpdateLayout();
            var v = Find<SpeedCheckView>(sheetLayer)!;
            Call(v, method, args);
        }
        void Board(bool stress, Action<LeaderboardTab>? then = null, double delay = 3.5)
        {
            ShowTab(1);
            if (stress) leaderboard!.ShowStress(); else Call(leaderboard!, "Show", 0);
            if (then != null) After(delay, () => then(leaderboard!));
        }
        var shots = new List<Shot>
        {
            // Test
            new("home", w, 860, () => { }),
            new("home-new", w, 860, () => { Records([]); home!.Refresh(); }),
            new("home-narrow", narrow, 680, () => { FillStores(); home!.Refresh(); }),
            new("home-cards", w, 1500, () => { FillStores(); Cards(); }),
            new("before-speed", w, 900, () => ShowOverlay(new PreflightOverlay(true, BenchmarkInfoCard.PlanText(), () => { }, () => { })), 2.5),
            new("before-heat", w, 900, () => ShowOverlay(new PreflightOverlay(false, "5 min, after a cool-down of up to 30 s", () => { }, () => { })), 2.5),
            new("stopped", w, 700, () => stageLayer.Children.Add(new ManualCancelled(() => { }))),
            new("error", w, 700, () => stageLayer.Children.Add(Overlays.Message("Benchmark stopped", "The graphics driver was restarted while a test was running.", () => { }))),
            new("tests-list", w, 900, BenchmarkInfoCard.OpenTestList),
            // results
            new("result-normal", w, 1560, () => Result(SampleResult(1.02), Mine())),
            new("result-fastest", w, 1560, () => Result(SampleResult(1.3), SampleRecord(1.3, 0, 2210))),
            new("result-below", w, 1700, () => Result(SampleResult(0.72), SampleRecord(0.72, 0, null))),
            new("result-first", w, 1560, () => { ModelStats(0); Result(SampleResult(1), Mine()); }),
            new("result-offline", w, 1560, () => { ModelStats(-1); Result(SampleResult(1), SampleRecord(1, 0, null)); }),
            new("result-unverified", w, 1700, () => Result(SampleResult(0.6, 1 << 5 | 1), SampleRecord(0.6, 1 << 5 | 1, null))),
            new("result-sending", w, 900, () => Result(SampleResult(1.02), SampleRecord(1.02, 0, null), v => Set(v, "submittingNow", true))),
            new("result-failed", w, 900, () => Result(SampleResult(1.02), SampleRecord(1.02, 0, null), v => Set(v, "submitError", "The server did not answer. Your result is safe on this PC."))),
            new("result-duel", w, 1900, () => Result(SampleResult(1.02), Mine(), v => { Set(v, "duel", SampleDuel()); Set(v, "highlights", SampleHighlights()); Set(v, "rank", 14); })),
            new("result-details", w, 3300, () => Result(SampleResult(1.02), Mine(), v => Set(v, "detailsOpen", true))),
            new("result-narrow", narrow, 680, () => Result(SampleResult(1.02), Mine())),
            new("result-tall", 800, 2600, () => Result(SampleResult(0.72), SampleRecord(0.72, 0, null))),
            new("run-earlier", w, 1300, () => OpenRun(Mine())),
            // heat test
            new("heat-setup", w, 800, OpenStressSetup),
            new("heat-holds", w, 1560, () => Heat(0.97)),
            new("heat-slows", w, 1560, () => Heat(0.82, v => v.SetSubmitted(""), cool: true)),
            new("heat-lot", w, 1560, () => Heat(0.55, v => v.SetError("The server did not answer."), flags: 1 << 5)),
            new("heat-narrow", narrow, 680, () => Heat(0.82)),
            new("heat-live", w, 1500, SampleLive, 1.2),
            new("heat-live-narrow", narrow, 680, SampleLive, 1.2),
            new("heat-stopped", w, 700, () => ShowOverlay(new AbortOverlay(42, () => { }))),
            new("heat-connection", w, 700, () => ShowOverlay(new ConnectionOverlay(() => { }, () => { })), 1.2),
            new("quit", w, 700, () => quitLayer.Children.Add(new QuitOverlay(() => { }, () => { }))),
            new("sensors", w, 1000, LiveSensorsView.Open, 2),
            // My PC
            new("mypc", w, 1700, () => { FillStores(); ShowTab(2); }),
            new("mypc-history", w, 2600, () => { FillStores(); ShowTab(2); Set(myPc!, "history", true); myPc!.Refresh(); }),
            new("mypc-new", w, 900, () => { Records([]); ShowTab(2); }),
            new("mypc-narrow", narrow, 680, () => { FillStores(); ShowTab(2); }),
            // tools
            new("speedcheck", w, 900, () => Speed("ShowIntro")),
            new("speedcheck-running", w, 900, () => { SpeedCheckView.Open(); Root.UpdateLayout(); _ = (Task)Call(Find<SpeedCheckView>(sheetLayer)!, "Measure")!; }, 9),
            new("speedcheck-power", w, 1000, () => Speed("ShowDiagnosis", SampleSpeed(0.6, true, ThermalLevel.Nominal), true)),
            new("speedcheck-heat", w, 1000, () => Speed("ShowDiagnosis", SampleSpeed(0.6, false, ThermalLevel.Serious), false)),
            new("speedcheck-fine", w, 900, () => Speed("ShowDiagnosis", SampleSpeed(0.98, false, ThermalLevel.Nominal), false)),
            new("speedcheck-compare", w, 900, () => Speed("ShowComparison", SampleSpeed(0.6, true, ThermalLevel.Nominal), SampleSpeed(0.95, false, ThermalLevel.Nominal))),
            new("pccheck", w, 1500, () => CertificateView.Open(Mine(), ModelStatsCache.Current, SampleParts(), null, true)),
            new("pccheck-below", w, 1500, () => CertificateView.Open(SampleRecord(0.72, 0, null), ModelStatsCache.Current, SampleParts(), null, false)),
            new("pccheck-none", w, 700, () => { Records([]); CertificateView.OpenLatest(() => { }); }),
            new("share", w, 900, () => ShareSheet.Run(ShowcaseRun.ForResult(SampleResult(1.02), Mine(), 14, "Faster than 82% of PCs tested"))),
            new("share-link", w, 700, () => ShareSheet.Link("My Surface Laptop 5, checked with ThermoHammer", ShareLinks.Cert(2210))),
            // rankings (the public list, read only)
            new("rankings", w, 1500, () => { FillStores(); Board(false); }, 5, true),
            new("rankings-filter", w, 1300, () => Board(false, l => { Set(l, "filterOpen", true); Call(l, "ShowFilter"); }), 5, true),
            new("rankings-all", w, 1300, () => Board(false, l => Press(l, "Show all")), 5, true),
            new("rankings-pick", w, 1300, () => Board(false, l => { Press(l, "Compare two"); PressRow(l, 0); }), 5, true),
            new("rankings-run", w, 1500, () => Board(false, l => { Press(l, "Cancel"); PressRow(l, 0); }), 7, true),
            new("rankings-compare", w, 1700, () => Board(false, l => { ClosePopup(l); Press(l, "Compare two"); PressRow(l, 0); PressRow(l, 1); }), 8, true),
            new("rankings-heat", w, 1300, () => { Board(false, ClosePopup, 0.1); After(0.3, () => leaderboard!.ShowStress()); }, 5, true),
            new("rankings-heat-filter", w, 1300, () => Board(true, l => { Set(l, "filterOpen", true); Call(l, "ShowFilter"); }), 5, true),
            new("rankings-heat-run", w, 1500, () => Board(true, l => PressRow(l, 0)), 7, true),
            new("rankings-heat-pick", w, 1100, () => Board(true, l => { ClosePopup(l); PressNamed(l, "Compare "); }), 5, true),
            new("rankings-heat-compare", w, 1500, () => Board(true, l => { PressNamed(l, "Compare "); After(0.3, () => Press(l, "2 of 2")); }), 7, true),
            new("rankings-heat-menu", 620, 420, () =>
            {
                Board(true, l => { ClosePopup(l); PressNamed(l, "Compare "); }, 3);
                After(4.5, () =>
                {
                    Click(Buttons(leaderboard!, w => w.Contains("Run B") || w.Contains("On the rankings")).FirstOrDefault());
                    After(0.8, () => ShowPopup(null));
                });
            }, 7, true),
            new("rankings-narrow", narrow, 680, () => Board(false, ClosePopup, 0.1), 5, true),
            new("rankings-offline", w, 800, () => { leaderboard = null; Board(false); }, 2),
            new("rankings-heat-offline", w, 900, () => { FillStores(); Board(true); }, 2),
            // every button at rest, under the mouse, pressed, focused and disabled; the text box; a tooltip
            new("states", 1000, 760, ShowStates, 1.5),
            new("tooltip", 460, 120, () =>
            {
                var tip = new ToolTip { Content = "Refresh the rankings", PlacementTarget = Root, IsOpen = true };
                After(0.5, () => { ShowPopup(tip); tip.IsOpen = false; });
            }, 1.2),
            // the dark ones
            new("share-card", ShareCardSize.w, ShareCardSize.h, () => ShowPicture(ShareCard.Render(ShowcaseRun.ForResult(SampleResult(1.02), Mine(), 14, "Faster than 82% of PCs tested")))),
            new("share-card-heat", ShareCardSize.w, ShareCardSize.h, () =>
            {
                var (sc, stamps) = SampleHeat(0.82, 0);
                ShowPicture(ShareCard.Render(ShowcaseRun.ForStress(sc, stamps, new PendingTestResult { Timestamp = Now(0), DeviceModel = "Surface Laptop 5", DeviceManufacturer = "Microsoft Corporation", OsVersion = "11 24H2" }, 812)));
            }),
            new("present", 1600, 900, () => stageLayer.Children.Add((FrameworkElement)Activator.CreateInstance(typeof(PresentWindow).GetNestedType("PresentView", Any)!,
                ShowcaseRun.ForResult(SampleResult(1.02), Mine(), 14, "Faster than 82% of PCs tested"))!), 2.5),
            new("stage-between", 1600, 900, () => stageLayer.Children.Add(new BenchmarkStage(bench))),
        };
        for (int i = 0; i < 6; i++)
        {
            int page = i;
            shots.Add(new($"welcome-{i + 1}", w, 860, () => welcomeLayer.Children.Add(new WelcomeView(() => { }, page)), 4));
        }
        shots.Add(new("welcome-narrow", narrow, 680, () => welcomeLayer.Children.Add(new WelcomeView(() => { }, 3)), 4));
        return shots;
    }

    private static readonly (double w, double h) ShareCardSize = (1080, 1350);

    /// <summary>A menu or a tooltip is a window of its own: its picture is put on the page's ground.</summary>
    private void ShowPopup(FrameworkElement? popup)
    {
        popup ??= PresentationSource.CurrentSources.OfType<System.Windows.Interop.HwndSource>().Select(s => s.RootVisual).OfType<FrameworkElement>()
            .Where(v => v is not Window).MaxBy(v => v.ActualHeight);
        if (popup == null) { Console.WriteLine("FAULT: nothing popped up"); return; }
        var bmp = new RenderTargetBitmap((int)(popup.ActualWidth * PictureScale), (int)(popup.ActualHeight * PictureScale), 96 * PictureScale, 96 * PictureScale, PixelFormats.Pbgra32);
        bmp.Render(popup);
        var ground = new Grid { Background = D.Bg.Brush() };
        ground.Children.Add(new Image { Source = bmp, Stretch = Stretch.None });
        stageLayer.Children.Add(ground);
    }

    private void ShowStates()
    {
        var table = new Grid { Margin = new Thickness(24) };
        string[] states = ["At rest", "Mouse over", "Pressed", "Keyboard focus", "Disabled"];
        (string name, Func<Button> make)[] kinds =
        [
            ("Primary", () => D.Primary("See rankings", () => { })), ("Secondary", () => D.Secondary("Swap sides", () => { })), ("Quiet", () => D.Quiet("Run again", () => { })),
            ("Small", () => D.Small("Compare", () => { })), ("Small green", () => D.Small("Add", () => { }, D.Teal)), ("Small amber", () => D.Small("Fix", () => { }, D.Amber)),
            ("Small heat", () => D.Small("Delete", () => { }, D.EmberText)), ("Round", () => D.Round(Icons.Close, "Close", () => { })),
        ];
        for (int c = 0; c <= states.Length; c++) table.ColumnDefinitions.Add(new ColumnDefinition());
        for (int r = 0; r <= kinds.Length + 1; r++) table.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        void Put(FrameworkElement e, int r, int c) { Grid.SetRow(e, r); Grid.SetColumn(e, c); e.Margin = new Thickness(6); e.VerticalAlignment = VerticalAlignment.Center; table.Children.Add(e); }
        for (int c = 0; c < states.Length; c++) Put(D.Caption(states[c]), 0, c + 1);
        for (int r = 0; r < kinds.Length; r++)
        {
            Put(D.Caption(kinds[r].name), r + 1, 0);
            for (int c = 0; c < states.Length; c++)
            {
                var b = kinds[r].make();
                Put(b, r + 1, c + 1);
                // the read-only states, set by hand: a picture has no mouse
                if (c == 1) b.SetValue((DependencyPropertyKey)typeof(UIElement).GetField("IsMouseOverPropertyKey", Any)!.GetValue(null)!, true);
                if (c == 2) typeof(System.Windows.Controls.Primitives.ButtonBase).GetProperty("IsPressed")!.GetSetMethod(true)!.Invoke(b, [true]);
                if (c == 3)
                {
                    // the ring is drawn as the button's focus visual: here laid over it
                    var ring = new Control { Style = b.FocusVisualStyle, IsHitTestVisible = false };
                    Put(ring, r + 1, c + 1);
                    ring.VerticalAlignment = VerticalAlignment.Stretch;
                }
                if (c == 4) b.IsEnabled = false;
            }
        }
        var box = new TextBox { Text = "Text typed in a box, part of it selected", FontSize = 16, FontFamily = Forge.Face(Forge.W.Regular).Item1 };
        var field = Ui.Box(box, D.Interact, 24, 14);
        Put(field, kinds.Length + 1, 1);
        Grid.SetColumnSpan(field, 4);
        Put(D.Caption("Text box"), kinds.Length + 1, 0);
        stageLayer.Children.Add(new Grid { Background = D.Bg.Brush(), Children = { table } });
        After(0.3, () => { box.Focus(); box.Select(5, 5); });
    }

    private void ShowPicture(ImageSource image) => stageLayer.Children.Add(new Image { Source = image, Stretch = Stretch.Uniform });

    // ── reaching in: the views keep their state private, and so do the stores ──

    private const BindingFlags Any = BindingFlags.Instance | BindingFlags.Static | BindingFlags.NonPublic | BindingFlags.Public;

    private static void Set(object target, string name, object? value)
    {
        var type = target as Type ?? target.GetType();
        var field = type.GetField(name, Any) ?? type.GetField($"<{name}>k__BackingField", Any) ?? throw new MissingFieldException(type.Name, name);
        field.SetValue(target is Type ? null : target, value);
    }

    private static object? Call(object target, string method, params object?[] args) =>
        (target.GetType().GetMethods(Any).FirstOrDefault(m => m.Name == method && m.DeclaringType == target.GetType() && m.GetParameters().Length == args.Length)
            ?? throw new MissingMethodException(target.GetType().Name, method)).Invoke(target, args);

    private static void Connected(bool online) => Set(NetworkMonitor.Shared, "connected", online);

    private void After(double seconds, Action act) => _ = Dispatcher.InvokeAsync(async () => { await Task.Delay(TimeSpan.FromSeconds(seconds)); act(); });

    private static IEnumerable<DependencyObject> Tree(DependencyObject d)
    {
        yield return d;
        for (int i = 0; i < VisualTreeHelper.GetChildrenCount(d); i++) foreach (var x in Tree(VisualTreeHelper.GetChild(d, i))) yield return x;
    }

    private static T? Find<T>(DependencyObject root) where T : DependencyObject => Tree(root).OfType<T>().FirstOrDefault();

    /// <summary>Every word a control shows, or its accessibility name.</summary>
    private static string Words(DependencyObject d) =>
        System.Windows.Automation.AutomationProperties.GetName(d) + " " + string.Join(" ", Tree(d).OfType<TextBlock>().Select(t => t.Text));

    private static List<Button> Buttons(DependencyObject root, Func<string, bool> words) => Tree(root).OfType<Button>().Where(b => b.IsVisible && words(Words(b))).ToList();

    private static void Click(Button? b) => b?.RaiseEvent(new RoutedEventArgs(System.Windows.Controls.Primitives.ButtonBase.ClickEvent, b));

    private static void Press(DependencyObject root, string words) => Click(Buttons(root, w => w.Contains(words)).FirstOrDefault());

    private static void PressRow(DependencyObject root, int index) => Click(Buttons(root, w => w.StartsWith("Number ")).ElementAtOrDefault(index));

    /// <summary>The first two buttons whose accessibility name starts so (the compare toggles of two rows).</summary>
    private static void PressNamed(DependencyObject root, string start)
    {
        for (int i = 0; i < 2; i++) Click(Buttons(root, w => w.StartsWith(start)).ElementAtOrDefault(i));
    }

    private static void ClosePopup(DependencyObject root) => Click(Buttons(root, w => w.StartsWith("Close")).FirstOrDefault());

    // ── made-up runs ──

    private static double Now(double daysAgo) => DateTimeOffset.UtcNow.AddDays(-daysAgo).ToUnixTimeMilliseconds() / 1000.0;

    /// <summary>The model's statistics: [runs] others' (0: the server knows the model but has no run; −1: nothing known).</summary>
    private static void ModelStats(int runs)
    {
        int median = SampleResult(1).Total;
        var s = SectionScores.Of(SampleResult(1));
        Set(typeof(ModelStatsCache), "stats", runs < 0 ? null : new ModelStats("Surface Laptop 5", runs,
            runs == 0 ? null : new ModelStats.Spread(median, (int)(median * 0.93), (int)(median * 1.08), (int)(median * 1.22)),
            runs == 0 ? null : new() { ["cpu"] = s.Cpu, ["mem"] = (int)(s.Mem * 1.03), ["gpu"] = (int)(s.Gpu * 0.95), ["ux"] = s.Ux, ["ai"] = (int)(s.Ai * 1.06) },
            null, null));
        Set(typeof(ModelStatsCache), "fetchedAt", DateTime.UtcNow);
    }

    private static BenchmarkResult SampleResult(double k, int flags = 0)
    {
        double Q(double v) => Math.Round(v * k, 2);
        GpuTestResult Gpu(GpuTest t, double fps) => new(t, true, Q(fps), Q(fps * 0.8), 6000, 97.5f, BenchmarkScore.Points(t, Q(fps)));
        double[] ips = [412.5, 21.25, 5.5, 3.12, 50.75, 3100.5];
        var ai = AiTests.All.SelectMany((t, i) => new[] { new AiRun(t, AiAccel.Cpu, Q(ips[i])), new AiRun(t, AiAccel.Gpu, Q(ips[i] * 2.5), null, 0.99) }).ToList();
        return new BenchmarkResult
        {
            ValidityFlags = flags, GpuName = "Intel Iris Xe Graphics",
            Cpu = new CpuResult(CpuTests.All.Select(t => new CpuTestRun(t, t.Labels().Select((n, i) => (n, Q((t.MultiCore() ? 9000 : 2100) + i * 160))).ToList())).ToList()),
            Mem = new MemResult(new RamResult(Q(61.25), Q(30.5), Q(20.75), 130.5 / k), new StorageResult(Q(2100.5), Q(1500.25), Q(31000), Q(14000), true, 512),
                new DbResult(Q(14100.5), Q(337000.25), Q(41000.75))),
            Gpu = [Gpu(GpuTest.LakeValley, 90.25), Gpu(GpuTest.NeonCity, 21.5), Gpu(GpuTest.NeonCityRT, 9.75)],
            Ux = new UxResult(new WebResult(Q(2400.5), Q(3800.25), Q(2600), Q(4200.75), Q(3200.5)), new ScrollResult(Q(60000), 0.5), new GalleryResult(Q(190.25), Q(140.5), Q(150.75)), Q(300.25),
                new VideoResult([new(VideoClip.Avc4k, 310.5, "Microsoft H264", true), new(VideoClip.Hevc4k, 290.25, "HEVC", true), new(VideoClip.Vp94k, 280, "VP9", true),
                    new(VideoClip.Av14k, 160.75, "AV1", true), new(VideoClip.Hevc8k, 40.5, "HEVC", true), new(VideoClip.Av18k, 0, null, false, "unsupported")]),
                new ExportResult([new(ExportJob.Avc4k, 120.5, 31.25, "Intel H.264", true), new(ExportJob.Hevc4k, 110.25, 30.5, "Intel HEVC", true),
                    new(ExportJob.Av14k, 0, 0, null, false, "no encoder"), new(ExportJob.Hevc8k, 25.5, 29.75, "Intel HEVC", true)]),
                new QrResult(Q(920.5), 32, 0, 410.2, "Windows")),
            Ai = new AiResult(ai, null),
        };
    }

    private static BenchmarkRecord SampleRecord(double k, int flags, int? serverId, double daysAgo = 0, string os = "11 24H2", string build = "26100.6584")
    {
        var specs = new DeviceSpecs { CpuCores = 10, CpuThreads = 12, CpuLayout = "2+8", CpuMaxMhz = 4400, CpuBaseMhz = 1700 };
        var r = BenchmarkRecord.From(SampleResult(k, flags), os, build, DeviceInfo.Model, specs);
        r.Timestamp = DateTime.Now.AddDays(-daysAgo).AddHours(-1.3);
        r.Submitted = serverId != null;
        r.ServerId = serverId;
        return r;
    }

    private static void Records(List<BenchmarkRecord> runs) => Set(BenchmarkHistoryStore.Shared, "Records", runs);

    private static void FillStores()
    {
        Records([SampleRecord(0.91, 0, 1900, 61, "11 23H2", "22631.4317"), SampleRecord(0.97, 0, 1951, 48, "11 23H2", "22631.4317"), SampleRecord(0.62, 1 << 5, null, 40, "11 23H2", "22631.4317"),
            SampleRecord(1.01, 0, 2054, 21), SampleRecord(0.96, 0, 2101, 12), SampleRecord(1.05, 0, null, 5), SampleRecord(1.02, 0, 2210, 0)]);
        Set(PendingResultStore.Shared, "Results", new List<PendingTestResult>
        {
            new() { Timestamp = Now(1), DurationSeconds = 300, TestDurationType = 0, TestThreadingType = 1, FinalStability = 82.4, MinStability = 78, DeviceModel = "Surface Laptop 5",
                DeviceManufacturer = "Microsoft Corporation", OsVersion = "11 24H2", ValidityFlags = 0, Stamps = SampleHeat(0.82, 0).stamps.Select(s => new DeviceHammerStamp(s.ElapsedMs, s.IpsTotal, s.ThermalState)).ToList() },
        });
    }

    private void Cards()
    {
        challengeCard.Content = new ChallengeCard(new PendingChallenge(2041, DateTime.UtcNow, new ChallengeOpponent("Galaxy S25 Ultra", 2, 41250, new SectionScores(8900, 8100, 9200, 7600, 7450))), () => { }, () => { });
        var mine = new RunRef(2210, "Surface Laptop 5", 4, 40100);
        answerCard.Content = new ChallengeAnswerCard(new ChallengeAnswer(new RunRef(2230, "MacBook Air M4", 3, 47300), mine, false, "A MacBook Air M4 took your challenge and won by 18%"), 2, () => { });
        var last = SampleRecord(1, 0, 1951, 48, "11 23H2", "22631.4317");
        benchUpdateCard.Content = new BenchmarkUpdateCard(new BenchmarkUpdateImpact.Prompt("k", last, new("11 23H2", "22631.4317"), new("11 24H2", "26100.6584")), () => { }, () => { });
        RunRecord Heat(double pct, string os) => new(Guid.NewGuid(), Now(3), "Surface Laptop 5", os, null, 0, 1, pct, 140, 0, 95);
        updateCard.Content = new UpdateImpactCard(new UpdateImpact.Comparison("k", new([Heat(91, "11 23H2")]), new([Heat(82, "11 24H2")]), -9, 3, UpdateImpact.Verdict.Slower), _ => { }, () => { });
        foreach (var c in new[] { challengeCard, answerCard, benchUpdateCard, updateCard }) c.Visibility = Visibility.Visible;
    }

    private static List<Highlight> SampleHighlights() => [new("Faster than 82% of PCs tested", "faster than 82% of PCs tested", "platform"), new("The 3rd fastest Surface tested", "the 3rd fastest Surface tested", "brand")];

    private static ChallengeDuel SampleDuel() => new(new RunRef(2041, "Galaxy S25 Ultra", 2, 41250), true, 0.06,
        [new("cpu", "CPU", 8900, 8100), new("mem", "MEMORY", 7800, 8000), new("gpu", "GRAPHICS", 6100, 9200), new("ux", "UX", 8300, 7600), new("ai", "AI", 9900, 7450)],
        "You won by 6%", "Your Surface Laptop 5 beat a Galaxy S25 Ultra.");

    private static Dictionary<string, int> SampleParts() => new() { ["storage"] = 9400, ["ram"] = 9100, ["database"] = 8800 };

    /// <summary>A heat test of five minutes that ends at [end] of its starting speed, a stamp a second.</summary>
    private static (Scorecard sc, List<StampV2> stamps) SampleHeat(double end, int flags)
    {
        const double baseline = 8_400_000;
        var stamps = new List<StampV2>();
        for (int s = 1; s <= 300; s++)
        {
            double fall = s < 60 ? 0 : Math.Min(1, (s - 60) / 90.0), k = 1 - (1 - end) * fall + 0.008 * Math.Sin(s * 0.9) + 0.005 * Math.Sin(s * 0.23);
            stamps.Add(new StampV2(s * 1_000_000_000L, 1_000_000_000L, (long)(baseline * k), [], 0.99, end > 0.95 ? 0 : fall > 0.7 ? end < 0.7 ? 2 : 1 : 0, 0.98, 0, 1, 3900 * k));
        }
        double kept = stamps.Average(x => x.IpsTotal) / baseline * 100;
        return (new Scorecard { BaselineIps = baseline, DeliveredCapacity = kept, SustainedRatio = end * 100, MinSustained = end * 100 - 1, ThrottleOnsetSec = end > 0.95 ? null : 84,
            TimeInThrottlePct = end > 0.95 ? 0 : 71, Confidence = 96, ValidityFlags = flags }, stamps);
    }

    private static SpeedResult SampleSpeed(double kept, bool saver, ThermalLevel thermal) => new(Now(0.01),
        Enumerable.Range(0, 30).Select(i => 5200 * (i < 6 ? 1 : Math.Max(kept, 1 - (i - 5) * 0.08)) * (1 + 0.012 * Math.Sin(i * 1.7))).ToList(), saver, !saver, true, saver ? "BALANCED" : "BEST PERFORMANCE", thermal);

    /// <summary>The heat test's live view, three minutes in.</summary>
    private void SampleLive()
    {
        var (_, stamps) = SampleHeat(0.82, 0);
        int workers = 12;
        var s = new StressState
        {
            Phase = RunPhase.Measured, Elapsed = 178, Duration = 300, Stamps = stamps.Take(178).ToList(), BaselineIps = 8_400_000, LiveIps = 6_950_000, Attribution = Attribution.Thermal,
            WorkerRatios = Enumerable.Range(0, workers).Select(i => 0.96 - i * 0.022).ToArray(), Thermal = ThermalLevel.Fair, SystemLoad = 0.99,
            PreRunIps = Enumerable.Range(0, 30).Select(i => (i < 12 ? RunPhase.Warmup : RunPhase.Calibration, 8_400_000 * (0.7 + 0.01 * i))).ToList(),
        };
        var topology = new ClusterTopology([[0, 1, 2, 3], [4, 5, 6, 7, 8, 9, 10, 11]], ["PERF", "EFF"]);
        var tel = new TelemetrySample { Thermal = ThermalLevel.Fair, ZoneTempC = 71, CoreMhz = Enumerable.Range(0, workers).Select(i => 3900.0 - i * 90).ToArray(), BaseMhz = 1700, OnAc = true };
        // not in its own layer: that one is emptied while no heat test runs
        var ground = new Grid { Background = D.Bg.Brush() };
        ground.Children.Add(stressLive);
        stageLayer.Children.Add(ground);
        stressLive.Update(s, tel);
        reactor.Update(s, topology, false);
        ribbon.Update(s);
        constellation.Update(topology, s.WorkerRatios, workers, tel);
        horizon.Update(ThermalLevel.Fair, s.SystemLoad, s.Stamps.Select(x => x.ThermalState).ToList(), tel);
        xray.Update(s, topology, workers, tel);
        liveChips.Children.Clear();
        liveChips.Children.Add(D.Chip(AttributionWords(s.Attribution), D.Readable(Forge.AttributionColor(s.Attribution))));
    }
}
