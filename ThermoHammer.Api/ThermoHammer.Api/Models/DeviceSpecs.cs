using System.Globalization;
using System.Text.RegularExpressions;

namespace ThermoHammer.Api.Models;

/// <summary>
/// What a device is made of, as its app read it: cores, clocks and RAM. Descriptive only: it is never part of the signed text and
/// never a reason to refuse a run — a value outside what hardware can be is dropped to null (<see cref="Clean"/>). Every field is
/// optional, because each OS lets an app read different things (Windows alone can read the memory's speed and type; Apple does not
/// publish clocks). Stored on a run (<see cref="BenchmarkRun"/>, <see cref="Hammer"/>) as columns Specs_*.
/// </summary>
public class DeviceSpecs
{
    public const int MaxLayout = 16;
    public const int MaxRamType = 12;

    /// <summary>Physical cores, every kind together.</summary>
    public int? CpuCores { get; set; }
    /// <summary>Logical processors (threads).</summary>
    public int? CpuThreads { get; set; }
    /// <summary>Physical cores per core type, fastest first: "8+4" (8 performance, 4 efficiency), "1+3+4" (a phone's prime, big, little).</summary>
    public string? CpuLayout { get; set; }
    /// <summary>Android: the chip's top clock (the kernel's cpuinfo_max_freq). Windows: the highest clock seen during the run. MHz.</summary>
    public int? CpuMaxMhz { get; set; }
    /// <summary>Windows: the processor's base clock, MHz.</summary>
    public int? CpuBaseMhz { get; set; }
    /// <summary>The RAM the device was sold with, GB: 16, not the 15.7 the system can use.</summary>
    public int? RamGb { get; set; }
    /// <summary>Windows: the memory's configured speed in MT/s (DDR5-6000 → 6000).</summary>
    public int? RamSpeedMts { get; set; }
    /// <summary>Windows: DDR4, DDR5, LPDDR5X…</summary>
    public string? RamType { get; set; }
    /// <summary>Windows: memory modules the firmware lists.</summary>
    public int? RamModules { get; set; }

    private static readonly HashSet<string> RamTypes = new(StringComparer.Ordinal)
    {
        "DDR3", "DDR4", "DDR5", "LPDDR3", "LPDDR4", "LPDDR4X", "LPDDR5", "LPDDR5X",
    };

    private static readonly Regex Layout = new(@"^[1-9][0-9]{0,2}(\+[1-9][0-9]{0,2}){0,3}$", RegexOptions.Compiled);

    private static int? Within(int? v, int min, int max) => v is { } n && n >= min && n <= max ? n : null;

    /// <summary>A copy with every value that cannot be a real reading removed; null when nothing is left.</summary>
    public DeviceSpecs? Clean()
    {
        int? cores = Within(CpuCores, 1, 512);
        int? threads = Within(CpuThreads, 1, 1024);
        if (cores is { } c && threads is { } t && t < c) threads = null;
        string? layout = CpuLayout?.Trim();
        if (layout is null || layout.Length > MaxLayout || !Layout.IsMatch(layout)) layout = null;
        else if (cores is { } cc && layout.Split('+').Sum(int.Parse) != cc) layout = null;
        string? type = RamType?.Trim().ToUpperInvariant();
        if (type is null || !RamTypes.Contains(type)) type = null;

        var clean = new DeviceSpecs
        {
            CpuCores = cores,
            CpuThreads = threads,
            CpuLayout = layout,
            CpuMaxMhz = Within(CpuMaxMhz, 200, 10000),
            CpuBaseMhz = Within(CpuBaseMhz, 100, 10000),
            RamGb = Within(RamGb, 1, 4096),
            RamSpeedMts = Within(RamSpeedMts, 100, 20000),
            RamType = type,
            RamModules = Within(RamModules, 1, 64),
        };
        return clean.IsEmpty ? null : clean;
    }

    public bool IsEmpty => CpuCores is null && CpuThreads is null && CpuLayout is null && CpuMaxMhz is null && CpuBaseMhz is null
        && RamGb is null && RamSpeedMts is null && RamType is null && RamModules is null;

    private static readonly CultureInfo Inv = CultureInfo.InvariantCulture;

    private static string Ghz(int mhz) => (mhz / 1000.0).ToString("0.00", Inv) + " GHz";

    /// <summary>The device's cores, clocks and RAM as plain-words rows for a run page or a result screen: "12 cores (8 + 4) · 20 threads".</summary>
    public List<DetailRow> Rows()
    {
        var rows = new List<DetailRow>();
        if (CpuCores is not null || CpuThreads is not null)
        {
            var parts = new List<string>();
            if (CpuCores is { } c)
            {
                string kinds = CpuLayout is { } l && l.Contains('+') ? $" ({l.Replace("+", " + ")})" : "";
                parts.Add($"{c} {(c == 1 ? "core" : "cores")}{kinds}");
            }
            // a phone or an Apple chip has one thread per core: saying so adds nothing
            if (CpuThreads is { } t && t != CpuCores) parts.Add($"{t} {(t == 1 ? "thread" : "threads")}");
            rows.Add(new DetailRow { Label = "Cores", Value = string.Join(" · ", parts), Number = CpuCores ?? CpuThreads });
        }
        if (CpuMaxMhz is { } max) rows.Add(new DetailRow { Label = "Max clock", Value = Ghz(max), Number = max / 1000.0, Better = "higher" });
        if (CpuBaseMhz is { } baseMhz) rows.Add(new DetailRow { Label = "Base clock", Value = Ghz(baseMhz), Number = baseMhz / 1000.0 });
        if (RamGb is not null || RamType is not null || RamSpeedMts is not null)
        {
            string kind = RamType is { } ty ? (RamSpeedMts is { } sp ? $"{ty}-{sp}" : ty) : RamSpeedMts is { } s2 ? $"{s2} MT/s" : "";
            // soldered memory (LPDDR) is listed by the firmware as chips, not sticks: a count of them says nothing
            string modules = RamModules is { } m && RamType is { } rt && !rt.StartsWith("LP", StringComparison.Ordinal)
                ? $" · {m} {(m == 1 ? "stick" : "sticks")}" : "";
            string size = RamGb is { } g ? $"{g} GB" : "";
            rows.Add(new DetailRow { Label = "RAM", Value = (size + (size.Length > 0 && kind.Length > 0 ? " " : "") + kind + modules).Trim(), Number = RamGb });
        }
        return rows;
    }
}
