using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using ThermoHammer.Engine;
using ThermoHammer.UI;

namespace ThermoHammer;

// ─────────────────────────────────────────────────────────────────────────────
// THE MAIN WINDOW — the three destinations in a left rail (Test, Rankings,
// My PC), each a centred column (two on a wide window); over them the
// stress test's live view, Before we start and the stress result, the benchmark
// stage and its result, and the sheets (PC check, an earlier run, share).
// ─────────────────────────────────────────────────────────────────────────────

public partial class MainWindow : Window
{
    private readonly StressEngine engine = StressEngine.Shared;
    private readonly BenchmarkEngine bench = BenchmarkEngine.Shared;

    private bool runBenchmark = true;          // the run Before we start is for: benchmark or stress test
    private TestDuration duration = TestDuration.Minutes5;
    private StressThreadingType threading = StressThreadingType.Multi;
    private int tab;                           // 0 Test (Home) · 1 Rankings · 2 My PC

    // the stress test's live instruments (shown while it runs)
    private readonly ThermalReactor reactor = new();
    private readonly ThroughputRibbon ribbon = new();
    private readonly CoreConstellation constellation = new();
    private readonly ThermalHorizon horizon = new();
    private readonly ThermalXRay xray = new();
    private readonly Flex liveChips = Ui.VStack(6);
    private readonly StressLiveView stressLive;

    // Home's cards that come and go
    private readonly ContentControl updateCard = new() { Visibility = Visibility.Collapsed }, benchUpdateCard = new() { Visibility = Visibility.Collapsed };
    private readonly ContentControl challengeCard = new() { Visibility = Visibility.Collapsed }, answerCard = new() { Visibility = Visibility.Collapsed };

    // chrome
    private readonly ContentControl railNav = new(), content = new();
    private readonly TextBlock onlineText = D.Caption("", 14);
    private readonly System.Windows.Shapes.Ellipse onlineDot = D.Dot(D.Mint);
    private readonly TextBlock heatText = D.Caption("", 14);
    private readonly System.Windows.Shapes.Ellipse heatDot = D.Dot(D.Mint);
    private readonly Grid stressLayer = new(), overlays = new(), stageLayer = new(), sheetLayer = new(), welcomeLayer = new(), quitLayer = new();
    private bool quitConfirmed;
    private HomeView? home;
    private LeaderboardTab? leaderboard;
    private MyRunsView? myPc;

    // overlays
    private bool showPreflight;
    private Scorecard? retainedScorecard;
    private List<StampV2> retainedStamps = [];
    private Guid? currentPendingId;
    private PendingTestResult? retainedPending;   // the run the result shows (kept after its pending copy is submitted and deleted)
    private int? stressServerId;                  // its id on the board once submitted: the share link

    public MainWindow()
    {
        InitializeComponent();
        // a common laptop (1920×1080 at 150%) has only about 1280×680 device-independent pixels to work with: never open bigger than the screen
        var work = SystemParameters.WorkArea;
        MinWidth = Math.Min(MinWidth, work.Width); MinHeight = Math.Min(MinHeight, work.Height);
        Width = Math.Min(Width, work.Width); Height = Math.Min(Height, work.Height);
        Background = D.Bg.Brush();
        stressLive = new StressLiveView(engine.Abort,
            Ui.VStack(8, reactor.Align(HorizontalAlignment.Center), liveChips.Align(HorizontalAlignment.Center)), ribbon, constellation, horizon, xray);
        Root.Children.Add(Body());
        Root.Children.Add(stressLayer);
        Root.Children.Add(overlays);
        Root.Children.Add(stageLayer);
        Root.Children.Add(sheetLayer);
        Root.Children.Add(welcomeLayer);
        Sheets.Attach(sheetLayer);
        // Esc closes the top card or screen opened over everything (share menu, PC check, an earlier run) before anything under it
        PreviewKeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Escape && Sheets.CloseTop()) e.Handled = true; };
        Root.Children.Add(quitLayer);

        Nav.ToHome = () => ShowTab(0);
        Nav.ToRankings = stress => { ShowTab(1); if (stress) leaderboard?.ShowStress(); };
        Nav.ToMyPc = () => ShowTab(2);
        Nav.OpenRun = OpenRun;
        Nav.RunBenchmark = () => { Sheets.CloseAll(); runBenchmark = true; OpenPreflight(); };

        engine.Changed += Refresh;
        engine.RunEnded += HandleRunEnd;
        bench.Changed += RefreshBench;
        NetworkMonitor.Shared.Changed += Refresh;
        // challenges: the card follows the waiting challenge; back online, look up its run and ask who took this PC's challenges
        ChallengeStore.Shared.Changed += RefreshChallengeCards;
        NetworkMonitor.Shared.Changed += RefreshChallenges;
        // Windows is signing out or shutting down: the close question must not hold that up
        Application.Current.SessionEnding += (_, _) => sessionEnding = true;
        Activated += (_, _) => { bench.WindowActive(true); engine.WindowActive(true); if (tab == 0) RefreshChallenges(); };
        Deactivated += (_, _) => { bench.WindowActive(false); engine.WindowActive(false); };
        SourceInitialized += (_, _) => { LightTitleBar(); Forge.PixelsPerDip = VisualTreeHelper.GetDpi(this).PixelsPerDip; };
        DpiChanged += (_, e) => { Forge.PixelsPerDip = e.NewDpi.PixelsPerDip; InvalidateVisualTree(Root); };

        // telemetry: the live instruments and the cards follow the machine twice a second
        var timer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(500) };
        timer.Tick += (_, _) => { if (!engine.IsRunning) Refresh(); };
        timer.Start();

        ShowTab(0);
        Refresh();
        RefreshBench();
        if (!Settings.Bool("welcome.seen") && !App.AutoBenchmark && !App.AutoStress || App.Arg("--welcome") != null) ShowWelcome();
        Loaded += (_, _) =>
        {
            RefreshChallengeCards();
            RefreshChallenges();
            if (App.AutoBenchmark)
            {
                runBenchmark = true;
                // `--only gpu,ux`: just those sections (checks)
                if (App.Arg("--only") is { } only) bench.Only = only.Split(',').ToHashSet();
                bench.Start();
            }
            if (App.AutoStress) { runBenchmark = false; engine.StartTest(TestDuration.Minutes5, StressThreadingType.Multi); }
            if (App.Arg("--tab") == "leaderboard") ShowTab(1);
            if (App.Arg("--tab") == "mypc") ShowTab(2);
            if (App.Arg("--screenshot") is { } shot) _ = App.Arg("--pictures") is { } which ? Pictures(shot, which) : Screenshot(shot);
        };
    }

    // ── full screen while the benchmark runs ──
    // The browser tests render at a fixed 1920×1080 physical pixels on the phones. The stage is as big as the window, so on a PC
    // the window has to give it that room, or a small window would render fewer pixels and score higher: the benchmark runs on
    // the whole monitor (the phones' stage is full screen too) and the window goes back when it ends.

    [StructLayout(LayoutKind.Sequential)] private struct NativeRect { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] private struct MonitorInfo { public int Size; public NativeRect Monitor, Work; public int Flags; }
    [DllImport("user32.dll")] private static extern IntPtr MonitorFromWindow(IntPtr hwnd, int flags);
    [DllImport("user32.dll")] private static extern bool GetMonitorInfo(IntPtr monitor, ref MonitorInfo info);
    [DllImport("user32.dll")] private static extern bool SetWindowPos(IntPtr hwnd, IntPtr after, int x, int y, int cx, int cy, uint flags);

    private bool fullScreen;
    private bool wasMaximized;
    private Rect windowedBounds;

    private void SetFullScreen(bool on)
    {
        if (on == fullScreen) return;
        var hwnd = new WindowInteropHelper(this).Handle;
        if (hwnd == IntPtr.Zero) return;
        if (on)
        {
            // find the monitor first: if that fails the window stays exactly as it is
            var info = new MonitorInfo { Size = Marshal.SizeOf<MonitorInfo>() };
            if (!GetMonitorInfo(MonitorFromWindow(hwnd, 2 /* nearest */), ref info)) return;
            wasMaximized = WindowState == WindowState.Maximized;
            windowedBounds = wasMaximized ? RestoreBounds : new Rect(Left, Top, Width, Height);
            if (wasMaximized) WindowState = WindowState.Normal;
            fullScreen = true;
            WindowStyle = WindowStyle.None;
            ResizeMode = ResizeMode.NoResize;
            // SWP_NOZORDER | SWP_FRAMECHANGED | SWP_SHOWWINDOW
            SetWindowPos(hwnd, IntPtr.Zero, info.Monitor.Left, info.Monitor.Top, info.Monitor.Right - info.Monitor.Left,
                info.Monitor.Bottom - info.Monitor.Top, 0x0004 | 0x0020 | 0x0040);
        }
        else
        {
            fullScreen = false;
            WindowStyle = WindowStyle.SingleBorderWindow;
            ResizeMode = ResizeMode.CanResize;
            Left = windowedBounds.Left; Top = windowedBounds.Top; Width = windowedBounds.Width; Height = windowedBounds.Height;
            if (wasMaximized) WindowState = WindowState.Maximized;
            LightTitleBar();
        }
    }

    protected override void OnClosing(System.ComponentModel.CancelEventArgs e)
    {
        if (!quitConfirmed && !sessionEnding && (engine.IsRunning || bench.IsRunning))
        {
            e.Cancel = true;
            if (quitLayer.Children.Count > 0) return;
            void Hide() => quitLayer.Children.Clear();
            var q = new QuitOverlay(Hide, () => { quitConfirmed = true; StopRuns(); Hide(); Close(); });
            quitLayer.Children.Add(q);
            Overlays.FadeIn(q);
            return;
        }
        if (sessionEnding) StopRuns();
        base.OnClosing(e);
    }

    private bool sessionEnding;

    /// <summary>Ends whatever is running so its workers stop and the PC may sleep again.</summary>
    private void StopRuns()
    {
        if (engine.IsRunning) engine.Abort();
        if (bench.IsRunning) bench.Stop();
    }

    /// <summary>The title bar in the app's light: a light frame even when Windows is set to dark (its buttons are dark then), and on Windows 11 the ground's own colour with ink words.</summary>
    private void LightTitleBar()
    {
        var hwnd = new WindowInteropHelper(this).Handle;
        int dark = 0;
        DwmSetWindowAttribute(hwnd, 20, ref dark, sizeof(int));
        int caption = ColorRef(D.Bg), text = ColorRef(D.Ink0);
        DwmSetWindowAttribute(hwnd, 35, ref caption, sizeof(int));
        DwmSetWindowAttribute(hwnd, 36, ref text, sizeof(int));
        static int ColorRef(Color c) => c.R | c.G << 8 | c.B << 16;   // 0x00BBGGRR
    }

    [DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);

    private static void InvalidateVisualTree(DependencyObject d)
    {
        if (d is UIElement e) e.InvalidateVisual();
        for (int i = 0; i < VisualTreeHelper.GetChildrenCount(d); i++) InvalidateVisualTree(VisualTreeHelper.GetChild(d, i));
    }

    // ── layout ──

    private UIElement Body()
    {
        var grid = new Grid();
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(252) });
        grid.ColumnDefinitions.Add(new ColumnDefinition());
        grid.Children.Add(Rail());
        Grid.SetColumn(content, 1);
        grid.Children.Add(content);
        return grid;
    }

    /// <summary>The left rail: the app's mark and name, Test / Rankings / My PC, the connection, Help.</summary>
    private UIElement Rail()
    {
        var icon = new Image { Source = new BitmapImage(new Uri("pack://application:,,,/Assets/AppIcon256.png")), Width = 32, Height = 32 };
        RenderOptions.SetBitmapScalingMode(icon, BitmapScalingMode.HighQuality);
        var brand = D.Row(10, icon, Ui.Text("ThermoHammer", 18, D.Ink0, Forge.W.Bold, display: true).Grow()).Pad(6, 0, 0, 0);
        var help = RailItem(Icons.Help, "Help & about", false, ShowWelcome);
        var col = new Grid();
        col.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        col.RowDefinitions.Add(new RowDefinition());
        col.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        col.Children.Add(Ui.VStack(22, brand, railNav));
        // a dot stays beside the first line when its words wrap
        foreach (var dot in new[] { onlineDot, heatDot }) { dot.VerticalAlignment = VerticalAlignment.Top; dot.Margin = new Thickness(0, 6, 0, 0); }
        var bottom = Ui.VStack(8, D.Row(9, onlineDot, onlineText.Grow()).Pad(14, 0, 4, 0), D.Row(9, heatDot, heatText.Grow()).Pad(14, 0, 4, 2), help);
        Grid.SetRow(bottom, 2);
        col.Children.Add(bottom);
        BuildRail();
        // a white card floating beside the content, as the phones' tab bar floats over theirs
        return D.Card(col, 12).Also(b => { b.Margin = new Thickness(16, 16, 0, 16); b.Padding = new Thickness(12, 18, 12, 12); });
    }

    private static Button RailItem(string icon, string label, bool on, Action pick)
    {
        var row = D.Row(12, Icons.Of(icon, on ? D.Ink0 : D.Ink1, 22, 1.8), Ui.Text(label, 16, on ? D.Ink0 : D.Ink1, on ? Forge.W.Bold : Forge.W.Medium, ui: true, wrap: true).Grow());
        var b = Ui.Button(row, pick, on ? D.Interact : Colors.Transparent, 22, 14, 10);
        b.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        b.MinHeight = 50;
        AutomationProperties.SetName(b, label + (on ? ", current" : ""));
        return b;
    }

    private void BuildRail()
    {
        var nav = Ui.VStack(4);
        (string icon, string label)[] items = [(Icons.Gauge, "Test"), (Icons.Rankings, "Rankings"), (Icons.Monitor, $"My {ShareLinks.Device}")];
        for (int i = 0; i < items.Length; i++)
        {
            int index = i;
            nav.Children.Add(RailItem(items[i].icon, items[i].label, tab == i, () => ShowTab(index)));
        }
        railNav.Content = nav;
    }

    private void ShowTab(int i)
    {
        tab = i;
        BuildRail();
        if (i == 0)
        {
            home ??= new HomeView([benchUpdateCard, updateCard, challengeCard, answerCard],
                runBenchmark: () => { runBenchmark = true; OpenPreflight(); },
                openStress: OpenStressSetup,
                openPcCheck: () => CertificateView.OpenLatest(() => { runBenchmark = true; OpenPreflight(); }),
                openRun: OpenRun,
                toPending: () => Nav.ToRankings(true),
                help: ShowWelcome);
            content.Content = home;
            home.Refresh();
            RefreshChallenges();
        }
        else if (i == 1)
        {
            // Take the challenge on a run's details comes back to Home, where the challenge card is
            leaderboard ??= new LeaderboardTab(() => ShowTab(0));
            content.Content = leaderboard;
            leaderboard.Appeared();
        }
        else
        {
            myPc ??= new MyRunsView();
            content.Content = myPc;
            myPc.Refresh();
        }
    }

    /// <summary>An earlier run of this PC as its result (Home's Details, My PC's Open its result), over the tabs.</summary>
    private void OpenRun(BenchmarkRecord rec)
    {
        Action close = () => { };
        var view = new BenchmarkResultView(null, rec, () => close(),
            onRetest: () => { close(); Sheets.CloseAll(); runBenchmark = true; OpenPreflight(); },
            onRankings: () => { Sheets.CloseAll(); ShowTab(1); });
        close = Sheets.ShowScreen(view, () => { home?.Refresh(); myPc?.Refresh(); });
    }

    private void OpenStressSetup() => StressSetupView.Open(duration, threading, (d, t) =>
    {
        duration = d;
        threading = t;
        runBenchmark = false;
        OpenPreflight();
    });

    // ── refresh ──

    private double Capacity => engine.State.BaselineIps > 0 ? Math.Min(110, engine.State.LiveIps / engine.State.BaselineIps * 100) : 100;

    private int ActiveWorkers => threading == StressThreadingType.Single ? 1 : engine.CoreCount;

    private void Refresh()
    {
        var s = engine.State;
        var tel = Telemetry.Shared.Current;
        var level = engine.IsRunning ? s.Thermal : tel.Thermal;
        if (!engine.IsRunning) s.Thermal = tel.Thermal;
        bool online = NetworkMonitor.Shared.IsConnected;
        onlineText.Text = online ? "Online" : "Offline. Results wait on this PC.";
        onlineDot.Fill = (online ? D.Mint : D.Amber).Brush();
        heatText.Text = tel.ZoneTempC is { } z ? $"{D.ThermalWord(level)} · {z:0} °C" : $"Heat level: {D.ThermalWord(level).ToLowerInvariant()}";
        heatDot.Fill = (level == ThermalLevel.Nominal ? D.Mint : D.ThermalColor(level)).Brush();
        // the stress test's live view covers the window while it runs
        bool live = engine.IsRunning;
        if (live != (stressLayer.Children.Count > 0))
        {
            stressLayer.Children.Clear();
            if (live) { Sheets.CloseAll(); stressLayer.Children.Add(stressLive); }
        }
        if (live)
        {
            stressLive.Update(s, tel);
            reactor.Update(s, engine.Topology, false);
            ribbon.Update(s);
            constellation.Update(engine.Topology, s.WorkerRatios, ActiveWorkers, tel);
            horizon.Update(level, s.SystemLoad, s.Stamps.Select(x => x.ThermalState).ToList(), tel);
            xray.Update(s, engine.Topology, ActiveWorkers, tel);
            RefreshChips();
        }
        RefreshUpdateCard();
        if (tab == 0 && !live) home?.RefreshStatus();
    }

    private bool chipsMeasured, chipsCooldown;
    private Attribution chipsAttribution = (Attribution)(-1);

    private void RefreshChips()
    {
        var s = engine.State;
        bool measured = s.Phase == RunPhase.Measured && s.Attribution != Attribution.None, cooling = s.Phase == RunPhase.Cooldown;
        if (measured == chipsMeasured && cooling == chipsCooldown && s.Attribution == chipsAttribution && !cooling) return;
        chipsMeasured = measured; chipsCooldown = cooling; chipsAttribution = s.Attribution;
        liveChips.Children.Clear();
        if (measured) liveChips.Children.Add(D.Chip(AttributionWords(s.Attribution), D.Readable(Forge.AttributionColor(s.Attribution))));
        if (cooling) liveChips.Children.Add(D.Chip($"Cooling down from {D.ThermalWord(s.Thermal).ToLowerInvariant()} · {(int)s.CooldownElapsed} s", D.Ice));
    }

    private static string AttributionWords(Attribution a) => a switch
    {
        Attribution.Thermal => "Slowed by heat or a power limit", Attribution.Contention => "Another app is using the processor",
        Attribution.Unknown => "Windows reports too little to say why", _ => "Clean run so far",
    };

    private BenchmarkUpdateImpact.Insight? shownBenchInsight;
    private UpdateImpact.Insight? shownInsight;

    /// <summary>Home's update cards: the benchmark's prompt (its comparison is on My PC) and the stress test's.</summary>
    private void RefreshUpdateCard()
    {
        var bi = engine.IsRunning || bench.IsRunning ? null : BenchmarkHistoryStore.Shared.UpdateInsight(DeviceInfo.Model, DeviceInfo.OsVersion, DeviceInfo.OsBuild);
        if (bi?.Signature != shownBenchInsight?.Signature)
        {
            shownBenchInsight = bi;
            benchUpdateCard.Content = bi is BenchmarkUpdateImpact.Prompt p ? new BenchmarkUpdateCard(p,
                () => { runBenchmark = true; OpenPreflight(); },
                () => { BenchmarkHistoryStore.Shared.Dismiss(p); RefreshUpdateCard(); }) : null;
            benchUpdateCard.Visibility = benchUpdateCard.Content == null ? Visibility.Collapsed : Visibility.Visible;
        }
        var insight = engine.IsRunning ? null : RunHistoryStore.Shared.Insight(DeviceInfo.Model, DeviceInfo.OsVersion, DeviceInfo.OsBuild);
        if (insight?.DismissKey == shownInsight?.DismissKey && (insight == null) == (shownInsight == null)) return;
        shownInsight = insight;
        updateCard.Content = insight == null ? null : new UpdateImpactCard(insight,
            rec =>
            {
                duration = (TestDuration)rec.DurationType;
                threading = (StressThreadingType)rec.ThreadingType;
                runBenchmark = false;
                OpenPreflight();
            },
            () => { RunHistoryStore.Shared.Dismiss(insight); RefreshUpdateCard(); });
        updateCard.Visibility = updateCard.Content == null ? Visibility.Collapsed : Visibility.Visible;
    }

    // ── challenges ──

    /// <summary>A challenge link (or one handed over by a second start): the challenge card on Home, the window in front.</summary>
    public void ReceiveChallenge(int runId, bool toFront)
    {
        ChallengeStore.Shared.Receive(runId, "link");
        if (!engine.IsRunning && !bench.IsRunning) { Sheets.CloseAll(); ShowTab(0); }
        if (toFront) BringToFront();
    }

    [DllImport("user32.dll")] private static extern bool ShowWindow(IntPtr hwnd, int command);
    [DllImport("user32.dll")] private static extern bool SetForegroundWindow(IntPtr hwnd);

    /// <summary>Restores the window (maximized again if it was) and brings it to the front; the second start allowed that before it quit.</summary>
    private void BringToFront()
    {
        var hwnd = new WindowInteropHelper(this).Handle;
        if (hwnd == IntPtr.Zero) return;
        if (WindowState == WindowState.Minimized) ShowWindow(hwnd, 9 /* SW_RESTORE */);
        Activate();
        SetForegroundWindow(hwnd);
    }

    /// <summary>Home is back (or the PC online again): looks up a waiting challenge's run if it isn't known yet, and asks who took
    /// this PC's challenges (ChallengeStore keeps that to once every 10 minutes) — never while a test runs.</summary>
    private void RefreshChallenges()
    {
        if (engine.IsRunning || bench.IsRunning) return;
        _ = ChallengeStore.Shared.FetchOpponent();
        _ = ChallengeStore.Shared.PollAnswers();
    }

    private void RefreshChallengeCards()
    {
        var store = ChallengeStore.Shared;
        challengeCard.Content = store.Pending is { } p ? new ChallengeCard(p,
            onTake: () => { runBenchmark = true; OpenPreflight(); },
            onNotNow: store.Dismiss) : null;
        var unseen = store.Unseen;
        answerCard.Content = unseen.Count > 0 ? new ChallengeAnswerCard(unseen[0], unseen.Count, () => store.MarkSeen(unseen[0])) : null;
        // an empty slot takes no room in the page's column (no gap above the next card)
        challengeCard.Visibility = challengeCard.Content == null ? Visibility.Collapsed : Visibility.Visible;
        answerCard.Visibility = answerCard.Content == null ? Visibility.Collapsed : Visibility.Visible;
    }

    // ── Before we start, run end, the stress result ──

    private void OpenPreflight()
    {
        if (engine.IsRunning || bench.IsRunning || showPreflight) return;
        Sheets.CloseAll();
        showPreflight = true;
        string cost = runBenchmark ? BenchmarkInfoCard.PlanText() : $"{duration.Seconds() / 60} min, after a cool-down of up to 30 s";
        var p = new PreflightOverlay(runBenchmark, cost,
            onProceed: () =>
            {
                CloseOverlay();
                showPreflight = false;
                if (runBenchmark) bench.Start(); else engine.StartTest(duration, threading);
                Refresh();
            },
            onCancel: () => { CloseOverlay(); showPreflight = false; Refresh(); });
        ShowOverlay(p);
    }

    private void ShowOverlay(UIElement e)
    {
        CloseOverlay();
        overlays.Children.Add(e);
        Overlays.FadeIn(e, 0.99);
    }

    private void CloseOverlay()
    {
        foreach (var c in overlays.Children.OfType<IDisposable>()) c.Dispose();
        overlays.Children.Clear();
    }

    private void HandleRunEnd()
    {
        var s = engine.State;
        if (s.Stamps.Count == 0)
        {
            if (engine.AbortedByUser) ShowOverlay(new AbortOverlay(s.Elapsed, CloseOverlay));
            return;
        }
        var sc = s.Scorecard;
        var wire = s.Stamps.Select(x => new DeviceHammerStamp(x.ElapsedMs, x.IpsTotal, x.ThermalState)).ToList();
        double baseline = Math.Max(1, s.BaselineIps);
        var pending = new PendingTestResult
        {
            Timestamp = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() / 1000.0,
            DurationSeconds = (int)s.Elapsed,
            TestDurationType = engine.Duration.Wire(),
            TestThreadingType = (int)engine.ThreadingType,
            MinStability = s.Stamps.Min(x => x.IpsTotal / baseline * 100),
            FinalStability = Capacity,
            WorstThermalState = s.Stamps.Max(x => x.ThermalState),
            Stamps = wire,
            DeviceModel = DeviceInfo.Model,
            DeviceManufacturer = DeviceInfo.Manufacturer,
            OsVersion = DeviceInfo.OsVersion,
            BaselineScore = (long)(sc?.BaselineIps ?? 0),
            DeliveredCapacity = sc?.DeliveredCapacity,
            SustainedRatio = sc?.SustainedRatio,
            ThrottleOnsetSec = sc?.ThrottleOnsetSec,
            Confidence = sc?.Confidence,
            ValidityFlags = sc?.ValidityFlags,
            SocModel = DeviceInfo.ShortCpu(DeviceInfo.CpuName),
            ClusterTopology = engine.Topology.Describe(),
            OsBuild = DeviceInfo.OsBuild,
            Specs = DeviceInfo.ReadSpecs(Telemetry.Shared.ClockPeakMhz),   // the highest clock Windows reported while this run lasted
        };
        PendingResultStore.Shared.Save(pending);
        currentPendingId = pending.Id;
        // local history for the before/after-update comparison (never uploaded), with the run's curve for sharing it later
        if (engine.WasCompleted && sc != null)
        {
            var curve = StressCurve.Downsample(StressCurve.OfBaseline(s.Stamps.Select(x => (x.ElapsedMs, (double)x.IpsTotal)), sc.BaselineIps));
            RunHistoryStore.Shared.Add(new RunRecord(pending.Id, pending.Timestamp, pending.DeviceModel, pending.OsVersion, pending.OsBuild,
                pending.TestDurationType, (int)engine.ThreadingType, sc.DeliveredCapacity, sc.ThrottleOnsetSec, sc.ValidityFlags, sc.Confidence,
                Curve: StressCurve.Compact(curve), CurveSeconds: Math.Round(s.Stamps[^1].ElapsedMs / 1000.0, 1), Specs: pending.Specs));
        }
        retainedScorecard = sc;
        retainedStamps = s.Stamps.ToList();
        retainedPending = pending;
        stressServerId = null;
        if (sc != null)
        {
            // offline: ask for a connection first — unless the run is unverified and can't be submitted anyway (as on the phones)
            if (!NetworkMonitor.Shared.IsConnected && sc.IsVerified) ShowConnection(); else ShowVerdict();
        }
        else if (engine.AbortedByUser) ShowOverlay(new AbortOverlay(s.Elapsed, CloseOverlay));
        Refresh();
    }

    /// <summary>No connection at the end of a verified run: Later keeps the result for the rankings, Retry submits it once online.</summary>
    private void ShowConnection() => ShowOverlay(new ConnectionOverlay(
        onRetry: () => ShowVerdict(autoSubmit: NetworkMonitor.Shared.IsConnected),
        onDismiss: () => ShowVerdict()));

    private void ShowVerdict(bool autoSubmit = false)
    {
        if (retainedScorecard is not { } sc) return;
        VerdictOverlay? v = null;
        var stamps = retainedStamps;
        var run = retainedPending;
        // the run as the share card and the presentation show it — built when asked, so the link follows a submit
        ShowcaseRun? Showcase() => run == null || stamps.Count == 0 ? null : ShowcaseRun.ForStress(sc, stamps, run, stressServerId);
        bool slowedCool = SpeedMath.SlowedWhileCool(sc.DeliveredCapacity, sc.ThrottleOnsetSec, stamps.Select(x => (x.ElapsedMs, x.ThermalState)).ToList());
        int minutes = run != null ? StressCurve.Minutes(run.TestDurationType) : (int)(engine.Duration.Seconds() / 60);
        v = new VerdictOverlay(sc, NetworkMonitor.Shared.IsConnected,
            onSubmit: async () =>
            {
                v!.SetSubmitting();
                try
                {
                    var p = PendingResultStore.Shared.Results.FirstOrDefault(r => r.Id == currentPendingId);
                    if (p == null) throw new BenchException("result not found");
                    var id = await Api.SubmitStress(p);
                    PendingResultStore.Shared.Delete(p.Id);
                    if (id is { } serverId)
                    {
                        stressServerId = serverId;
                        RunHistoryStore.Shared.SetServerId(p.Id, serverId);
                    }
                    v.SetSubmitted("In the rankings");
                }
                catch (Exception e)
                {
                    if (!NetworkMonitor.Shared.IsConnected) { ShowConnection(); return; }
                    v.SetError(e.Message);
                }
            },
            // a result is only shown for a run that finished: closing it is when the app may ask for a Store rating — but a stress result has
            // no verdict, "Faster than" line or duel to be pleased by, so it is not the happy moment (the benchmark's result is)
            onDismiss: () => { CloseOverlay(); retainedScorecard = null; Refresh(); ReviewPrompt.OnResultClosed(sc.IsVerified, complete: true, pleased: false); },
            onShare: () => { if (Showcase() is { } r) ShareSheet.Run(r); },
            onPresent: () => { if (Showcase() is { } r) PresentWindow.Open(r); },
            onExport: () => ExportStress(sc, stamps, run),
            onFindSpeed: slowedCool ? SpeedCheckView.Open : null,
            stamps: stamps, minutes: minutes,
            threading: (run?.TestThreadingType ?? 1) == 0 ? "1 thread" : "all cores",
            onCompare: () => Nav.ToRankings(true),
            // Run again: the same length and load, through the same before-we-start screen
            onRunAgain: () => { CloseOverlay(); retainedScorecard = null; runBenchmark = false; OpenPreflight(); Refresh(); });
        ShowOverlay(v);
        if (autoSubmit && sc.IsVerified) v.Submit();      // Retry on the connection overlay: the user asked for it
        else AutoSendUi.OnResult(eligible: sc.IsVerified && NetworkMonitor.Shared.IsConnected && run != null, alreadySent: stressServerId != null, send: v.Submit);   // on unless My PC's switch was turned off
    }

    /// <summary>EXPORT CSV of the stress run just finished: every stamp, against the calibration baseline.</summary>
    private static void ExportStress(Scorecard sc, List<StampV2> stamps, PendingTestResult? run)
    {
        double baseline = Math.Max(1, sc.BaselineIps);
        var rows = stamps.Select(x => new StressCsvRow(x.TNs / 1e9, x.IpsTotal, x.IpsTotal / baseline * 100, x.ThermalState, x.CpuMhz,
            x.SchedFracAvg * 100, x.SystemLoad * 100, x.Attribution));
        var at = run != null ? DateTimeOffset.FromUnixTimeMilliseconds((long)(run.Timestamp * 1000)).LocalDateTime : DateTime.Now;
        ShareSheet.SaveCsv(ShareLinks.CsvFileName(true, DeviceInfo.FullName, at), RunCsv.Stress(rows));
    }

    // ── the benchmark: the stage while it runs, then the result ──

    private BenchmarkStage? stage;
    private BenchmarkEngine.Phase shownPhase = BenchmarkEngine.Phase.Idle;

    private void RefreshBench()
    {
        if (bench.Current != shownPhase)
        {
            shownPhase = bench.Current;
            SetFullScreen(bench.IsRunning);
            stageLayer.Children.Clear();
            stage = null;
            if (bench.IsRunning)
            {
                Sheets.CloseAll();
                stage = new BenchmarkStage(bench);
                stageLayer.Children.Add(stage);
            }
            else if (bench.Current == BenchmarkEngine.Phase.Done && bench.Result is { } r && bench.Record is { } rec)
            {
                // closing a finished run's result is when the app may ask for a Store rating (ReviewPolicy has the limits)
                // ... and only after good news on the result (ReviewPolicy.Pleased: the verdict, "Faster than N%", a duel won)
                BenchmarkResultView? view = null;
                void Close() { bench.DismissResult(); ReviewPrompt.OnResultClosed(r.IsVerified, r.IsComplete, view?.Pleased ?? false); }
                view = new BenchmarkResultView(r, rec, Close,
                    onRetest: () => { Close(); runBenchmark = true; OpenPreflight(); },
                    onRankings: () => { Close(); ShowTab(1); });
                stageLayer.Children.Add(view);
                Overlays.FadeIn(view, 0.99);
                home?.Refresh();
            }
            else if (bench.Current == BenchmarkEngine.Phase.Done && bench.Error is { } e)
            {
                stageLayer.Children.Add(Overlays.Message("Benchmark stopped", e, bench.DismissResult));
            }
            else if (bench.Current == BenchmarkEngine.Phase.Idle && bench.Cancelled)
            {
                // stopped by the user: say so and that nothing was kept (the phones' TEST CANCELLED)
                var o = new ManualCancelled(() => { stageLayer.Children.Clear(); bench.DismissResult(); });
                stageLayer.Children.Add(o);
                Overlays.FadeIn(o);
            }
            if (!bench.IsRunning) { home?.Refresh(); myPc?.Refresh(); }
        }
        stage?.Refresh();
    }

    // ── welcome ──

    private void ShowWelcome()
    {
        if (engine.IsRunning || bench.IsRunning) return;
        welcomeLayer.Children.Clear();
        var w = new WelcomeView(() =>
        {
            Settings.Set("welcome.seen", true);
            welcomeLayer.Children.Clear();
        }, int.TryParse(App.Arg("--welcome"), out var page) ? page : 0);
        welcomeLayer.Children.Add(w);
        Overlays.FadeIn(w);
    }

    // ── checks: `--screenshot file.png [--after s]` saves the window and quits (with `--pictures`: UI/PictureMode.cs) ──

    /// <summary>`--after 45,160` takes one capture per time (seconds from start), as file-1.png, file-2.png….</summary>
    private async Task Screenshot(string path)
    {
        if (App.Arg("--size") is { } size && size.Split('x') is [var sw, var sh] && double.TryParse(sw, out var w) && double.TryParse(sh, out var h))
        {
            Width = w; Height = h;
        }
        var times = (App.Arg("--after") ?? "2").Split(',').Select(t => double.TryParse(t, out var v) ? v : 2).ToList();
        var start = DateTime.UtcNow;
        for (int i = 0; i < times.Count; i++)
        {
            var wait = start.AddSeconds(times[i]) - DateTime.UtcNow;
            if (wait > TimeSpan.Zero) await Task.Delay(wait);
            var dpi = VisualTreeHelper.GetDpi(this);
            var bmp = new RenderTargetBitmap((int)(Root.ActualWidth * dpi.DpiScaleX), (int)(Root.ActualHeight * dpi.DpiScaleY),
                dpi.PixelsPerInchX, dpi.PixelsPerInchY, PixelFormats.Pbgra32);
            bmp.Render(Root);
            var enc = new PngBitmapEncoder();
            enc.Frames.Add(BitmapFrame.Create(bmp));
            string file = times.Count == 1 ? path : Path.ChangeExtension(path, null) + $"-{i + 1}.png";
            using (var f = File.Create(file)) enc.Save(f);
        }
        if (!App.Flag("--stay")) Application.Current.Shutdown();
    }
}
