using System.Globalization;

namespace ThermoHammer.Engine;

/// <summary>One line of a device's hardware, already written: the server's `hardware` rows ({label, value, number?, better?}) read as they are.</summary>
public sealed record SpecRow(string Label, string Value, double? Number = null, string? Better = null);

/// <summary>
/// A device's specs in plain words, the server's wording (DeviceSpecs.Rows()) so a run's page, the phones and this PC say the same:
/// "12 cores (8 + 4) · 20 threads", "5.00 GHz", "32 GB DDR5-6000 · 2 sticks" ("8 cores" when the threads are as many as the cores). Soldered memory (LPDDR) shows no stick count: the firmware
/// lists it as chips. Rows: Cores, Max clock, Base clock, RAM — each only when known. No Windows calls here.
/// </summary>
public static class SpecsText
{
    private static readonly CultureInfo Inv = CultureInfo.InvariantCulture;

    private static string Ghz(int mhz) => (mhz / 1000.0).ToString("0.00", Inv) + " GHz";

    public static List<SpecRow> Rows(DeviceSpecs? specs)
    {
        var rows = new List<SpecRow>();
        if (specs?.Clean() is not { } s) return rows;
        if (s.CpuCores is not null || s.CpuThreads is not null)
        {
            var parts = new List<string>();
            if (s.CpuCores is { } c)
            {
                string kinds = s.CpuLayout is { } l && l.Contains('+') ? $" ({l.Replace("+", " + ")})" : "";
                parts.Add($"{c} {(c == 1 ? "core" : "cores")}{kinds}");
            }
            // a core with no hyper-threading / SMT has as many threads as cores: "8 cores · 8 threads" says nothing more than "8 cores"
            if (s.CpuThreads is { } t && t != s.CpuCores) parts.Add($"{t} {(t == 1 ? "thread" : "threads")}");
            rows.Add(new SpecRow("Cores", string.Join(" · ", parts)));
        }
        if (s.CpuMaxMhz is { } max) rows.Add(new SpecRow("Max clock", Ghz(max)));
        if (s.CpuBaseMhz is { } baseMhz) rows.Add(new SpecRow("Base clock", Ghz(baseMhz)));
        if (s.RamGb is not null || s.RamType is not null || s.RamSpeedMts is not null)
        {
            string kind = s.RamType is { } ty ? (s.RamSpeedMts is { } sp ? $"{ty}-{sp}" : ty) : s.RamSpeedMts is { } s2 ? $"{s2} MT/s" : "";
            string sticks = s.RamModules is { } m && s.RamType is { } rt && !rt.StartsWith("LP", StringComparison.Ordinal)
                ? $" · {m} {(m == 1 ? "stick" : "sticks")}" : "";
            string size = s.RamGb is { } g ? $"{g} GB" : "";
            rows.Add(new SpecRow("RAM", (size + (size.Length > 0 && kind.Length > 0 ? " " : "") + kind + sticks).Trim()));
        }
        return rows;
    }
}
