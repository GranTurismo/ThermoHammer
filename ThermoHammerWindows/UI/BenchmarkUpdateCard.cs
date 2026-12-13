using System.Globalization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

/// <summary>
/// "Did the update change my PC?" for the benchmark. On Home, the prompt: Windows changed and there's no benchmark run since — run it
/// again. On My PC, what the update changed: the median totals before and after as diverging bars (Overall, then each section), called
/// slower or faster only beyond 3 %. Wording is temporal ("after the update"), never causal.
/// </summary>
public sealed class BenchmarkUpdateCard : Grid
{
    /// <summary>Home's card for [prompt]: Re-test runs the benchmark, Not now dismisses it for this update.</summary>
    public BenchmarkUpdateCard(BenchmarkUpdateImpact.Prompt prompt, Action onRunBenchmark, Action onDismiss)
    {
        var col = Ui.VStack(12,
            D.Row(8, D.Dot(D.Ice), D.Eyebrow("Update detected", D.Ice)),
            D.Title($"{NewOs(prompt)} is new since your last test", 17),
            D.Caption($"See what the update changed. Your last speed test: {prompt.Last.Score.N0()} points, {Date(prompt.Last.Timestamp)}.", 13),
            D.Row(10, D.Small("Re-test", onRunBenchmark, D.Teal, filled: true), D.Link("Not now", onDismiss, D.Ink1)));
        Children.Add(D.Card(col, 20, D.Ice.WithAlpha(0.35)));
    }

    /// <summary>"Windows 11 25H2", or with the build when only the build changed ("Windows 11 24H2 (26100.7171)").</summary>
    public static string NewOs(BenchmarkUpdateImpact.Prompt p) =>
        p.Now.Version != null && p.Now.Version != p.Was.Version ? $"Windows {p.Now.Version}" : $"Windows {p.Now.Label}";

    /// <summary>The version the update brought, as My PC names it.</summary>
    public static string NewOs(BenchmarkUpdateImpact.Comparison c) =>
        c.After.Os.Version != null && c.After.Os.Version != c.Before.Os.Version ? $"Windows {c.After.Os.Version}" : $"Windows {c.After.Os.Label}";

    /// <summary>My PC's "What Windows … changed": Overall and each section, after against before, as diverging bars.</summary>
    public static FrameworkElement Impact(BenchmarkUpdateImpact.Comparison c)
    {
        var tint = c.Verdict switch { BenchmarkUpdateImpact.Verdict.Slower => D.Amber, BenchmarkUpdateImpact.Verdict.Faster => D.Teal, _ => D.Ink1 };
        string words = c.Verdict switch
        {
            BenchmarkUpdateImpact.Verdict.Slower => "Slower after the update", BenchmarkUpdateImpact.Verdict.Faster => "Faster after the update",
            _ => "No clear change",
        };
        var rows = new List<(string label, Color dot, double pct, bool bold)> { ("Overall", D.Ink0, c.DeltaPct, true) };
        rows.AddRange(c.Sections.Select(s => (D.SectionName(s.Key), D.Section(s.Key), s.DeltaPct, false)));
        int a = c.After.Runs.Count, b = c.Before.Runs.Count;
        var col = Ui.VStack(14,
            D.Title($"What {NewOs(c)} changed", 17),
            D.Caption($"{Runs(a, "after")} against {Runs(b, "before")} the update (the median of each side).", 13),
            D.Pill(words, tint),
            SectionBars.Percent(rows),
            D.Caption(c.Text + ".", 13, D.Ink1),
            D.Caption($"Same {ShareLinks.Device}, verified runs only. This shows what changed after the update — not what caused it.", 12, D.Ink2));
        return D.Card(col);
    }

    private static string Runs(int n, string side) => n == 1 ? $"Your run {side}" : $"Your {n} runs {side}";

    private static string Date(DateTime t) => t.ToString("d MMM", CultureInfo.InvariantCulture);
}
