using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using ThermoHammer.Engine;
using ThermoHammer.Engine.Ai;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// WHAT THE BENCHMARK RUNS — every test with its length (Home › More), the time
// the whole run takes ("About N min" on Run benchmark), and the ray-tracing
// check behind both: a PC without DirectX Raytracing skips GPU Test 3.
// ─────────────────────────────────────────────────────────────────────────────

public static class BenchmarkInfoCard
{
    private static string? rayTracingProblem;
    private static bool rayTracingChecked;
    private static Task? checking;

    /// <summary>Why GPU Test 3 can't run here (null where it can, or before the check is done).</summary>
    public static string? RayTracingProblem => rayTracingProblem;
    public static bool RayTracingChecked => rayTracingChecked;

    /// <summary>Building a Direct3D 12 device takes a moment: checked once, off the UI thread; [done] runs on the UI thread after.</summary>
    public static async void CheckRayTracing(Action? done = null)
    {
        if (!rayTracingChecked)
        {
            checking ??= Run();
            await checking;
        }
        done?.Invoke();

        static async Task Run()
        {
            string? why;
            try { why = await Task.Run(() => BenchmarkEngine.RayTracingSkipReason); }
            catch (Exception e) { why = $"the ray tracing check failed: {e.Message.Trim()}"; }
            rayTracingProblem = why;
            rayTracingChecked = true;
        }
    }

    /// <summary>The run's length in seconds: every test it will run, and about a minute getting ready (cooling, quiet, loading the scenes).</summary>
    public static int PlanSeconds()
    {
        var gpu = rayTracingChecked && rayTracingProblem != null ? GpuTests.All.Where(t => !t.RayTracing()) : GpuTests.All;
        return CpuTests.All.Sum(t => t.Seconds()) + MemTests.All.Sum(t => t.Seconds()) + gpu.Sum(t => t.Seconds()) +
               UxTests.All.Sum(t => t.Seconds()) + AiTests.All.Sum(t => t.Seconds()) + 60;
    }

    /// <summary>"About 9 min".</summary>
    public static string PlanText() => $"About {Math.Max(1, (int)Math.Round(PlanSeconds() / 60.0))} min";

    /// <summary>Opens the list of every test, grouped by section, with its length.</summary>
    public static void OpenTestList()
    {
        Action close = () => { };
        var col = Ui.VStack(16, D.Title("What the speed test runs", 22),
            D.Caption($"Five parts, {CpuTests.All.Length + MemTests.All.Length + GpuTests.All.Length + UxTests.All.Length + AiTests.All.Length} tests, " +
                      $"{PlanText().ToLowerInvariant()} in all. Every test is scored against the same reference device as the phones.", 13));
        col.Children.Add(D.Card(TestList(), 18));
        col.Children.Add(D.Secondary("Close", () => close(), height: 48));
        close = Sheets.Show(D.Sheet(col, 620), dismissOnScrim: true);
        if (!rayTracingChecked) CheckRayTracing();
    }

    private static FrameworkElement TestList()
    {
        var col = Ui.VStack(12);
        void Section(string key) => col.Children.Add(D.Row(8, D.Dot(D.Section(key)), D.Eyebrow(D.SectionName(key), D.Section(key))).Pad(0, col.Children.Count > 0 ? 8 : 0, 0, 0));
        Section("cpu");
        foreach (var t in CpuTests.All)
            col.Children.Add(Row(RunWords.Nice(t.Title()), CpuKernels(t) + (t.MultiCore() ? " — on every core" : ""), $"{t.Seconds()}s"));
        Section("mem");
        foreach (var t in MemTests.All)
            col.Children.Add(Row(RunWords.Nice(t.Title()), t switch
            {
                MemTest.Ram => "Read, write and copy on every core · random-access latency",
                MemTest.Storage => "Sequential and random 4 KB reads and writes · temp file, deleted after",
                _ => "SQLite like a messaging app · save, mark read, open chats",
            }, $"{t.Seconds()}s"));
        Section("gpu");
        foreach (var t in GpuTests.All)
        {
            bool skipped = t.RayTracing() && rayTracingChecked && rayTracingProblem != null;
            col.Children.Add(Row(RunWords.Nice(t.Title()), t switch
            {
                GpuTest.LakeValley => "Forest lake in daylight · sun shadows, water reflections",
                GpuTest.NeonCity => "Rainy neon city at night · 800+ lights, fog, wet streets",
                _ => skipped ? $"Skipped, 0 points — {rayTracingProblem}" : "Neon City with ray-traced reflections and shadows · DirectX Raytracing",
            }, skipped ? "—" : $"{t.Seconds()}s", skipped));
        }
        Section("ux");
        foreach (var t in UxTests.All)
            col.Children.Add(Row(RunWords.Nice(t.Title()), t switch
            {
                UxTest.Web => "WebView2 · page layout, Canvas, CSS and SVG animation, JavaScript",
                UxTest.Scroll => "Endless social feed built as it scrolls ever faster · no dropped frames",
                UxTest.Gallery => "12 MP JPEG, WebP and AVIF photos decoded and shown in a web page",
                UxTest.Photo => "GPU edits of a 12 MP photo · fisheye, blur, bokeh, sharpen, colour grade",
                UxTest.Video => "4K60 H.264, HEVC 10-bit, VP9, AV1 and 8K30 HEVC, AV1 · decoded flat out",
                UxTest.Export => "A 4K edit exported to H.264, HEVC, AV1 (+ 8K HEVC) · quality checked",
                _ => "32 camera frames · zxing-cpp scored",
            }, $"{t.Seconds()}s"));
        Section("ai");
        foreach (var t in AiTests.All)
            col.Children.Add(Row(RunWords.Nice(t.Title()), $"{t.Model()} · CPU and GPU", $"{t.Seconds()}s"));
        col.Children.Add(D.Caption("AI runs the phones' 8-bit models through ONNX Runtime: INT8 on the CPU, float16 on the GPU through DirectML, " +
            "half each. The NPU isn't scored: no NPU runtime reaches every device.", 12, D.Ink2).Pad(0, 6, 0, 0));
        return col;
    }

    /// <summary>The kernels a CPU test times, as one sentence fragment ("Matmul · fft · …"); the names come from BenchCore.</summary>
    private static string CpuKernels(CpuTest t)
    {
        string s;
        try { s = string.Join(" · ", t.Labels()).ToLowerInvariant(); }
        catch (Exception) { return t.Title().ToLowerInvariant() is { Length: > 0 } f ? char.ToUpperInvariant(f[0]) + f[1..] : ""; }
        return s.Length > 0 ? char.ToUpperInvariant(s[0]) + s[1..] : s;
    }

    private static FrameworkElement Row(string title, string text, string seconds, bool skipped = false) =>
        D.Row(12, Ui.VStack(2, D.Title(title, 14, skipped ? D.Ink2 : D.Ink0), D.Caption(text, 12, skipped ? D.Amber : D.Ink2)).Grow(),
            D.Mono(seconds, 13, D.Ink1));
}

/// <summary>Home's "Runs waiting to be sent": heat tests saved offline, in a card of their own; it hides itself when there are none.</summary>
public sealed class PendingRunsBanner : ContentControl
{
    private readonly Action onClick;

    public PendingRunsBanner(Action onClick)
    {
        this.onClick = onClick;
        HorizontalContentAlignment = HorizontalAlignment.Stretch;
        Loaded += (_, _) => { PendingResultStore.Shared.Changed += Refresh; Refresh(); };
        Unloaded += (_, _) => PendingResultStore.Shared.Changed -= Refresh;
        Refresh();
    }

    private void Refresh()
    {
        int count = PendingResultStore.Shared.Results.Count;
        Visibility = count > 0 ? Visibility.Visible : Visibility.Collapsed;
        Content = count > 0 ? D.Card(HomeView.MoreRow("⇡", D.Amber, $"{count} heat test{(count > 1 ? "s" : "")} waiting to be sent",
            "Saved while offline — send them from Rankings › Stays fast", onClick), 6) : null;
    }
}
