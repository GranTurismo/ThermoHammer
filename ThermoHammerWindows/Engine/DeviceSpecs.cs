using System.Text.Json.Serialization;

namespace ThermoHammer.Engine;

// ─────────────────────────────────────────────────────────────────────────────
// DEVICE SPECS — what this PC is made of (cores, clocks, memory), as the server
// takes it: an optional "specs" object next to appVersion/osBuild/socModel in the
// bodies of POST /benchmark and POST /hammer. Descriptive only: never part of the
// signed text, never a reason to refuse a run. Every field is optional and left
// out when Windows doesn't say. No Windows calls here, so the unit tests compile
// it as it is (DeviceInfo.ReadSpecs does the reading).
// ─────────────────────────────────────────────────────────────────────────────

/// <summary>
/// The wire shape (names in camelCase on the wire): physical cores and logical processors, the layout of core types (fastest first:
/// "8+4"), the highest clock Windows reported during the run, the base clock, the RAM as sold, and from the firmware's memory table
/// the speed (MT/s), the type (DDR5…) and the number of modules. A value outside what hardware can be is dropped, as the server does.
/// </summary>
public sealed record DeviceSpecs
{
    public int? CpuCores { get; init; }
    public int? CpuThreads { get; init; }
    public string? CpuLayout { get; init; }
    public int? CpuMaxMhz { get; init; }
    public int? CpuBaseMhz { get; init; }
    public int? RamGb { get; init; }
    public int? RamSpeedMts { get; init; }
    public string? RamType { get; init; }
    public int? RamModules { get; init; }

    [JsonIgnore]
    public bool IsEmpty => CpuCores is null && CpuThreads is null && CpuLayout is null && CpuMaxMhz is null && CpuBaseMhz is null
        && RamGb is null && RamSpeedMts is null && RamType is null && RamModules is null;

    /// <summary>The memory types the server takes (SMBIOS has no code for the "X" variants: LPDDR4X and LPDDR5X report as LPDDR4 and LPDDR5).</summary>
    public static readonly string[] RamTypes = ["DDR3", "DDR4", "DDR5", "LPDDR3", "LPDDR4", "LPDDR4X", "LPDDR5", "LPDDR5X"];

    private static int? Within(int? v, int min, int max) => v is { } n && n >= min && n <= max ? n : null;

    /// <summary>
    /// A copy with every value that cannot be a real reading removed (the server's own limits), null when nothing is left: what the board
    /// will keep is what is saved and shown here.
    /// </summary>
    public DeviceSpecs? Clean()
    {
        int? cores = Within(CpuCores, 1, 512), threads = Within(CpuThreads, 1, 1024);
        if (cores is { } c && threads is { } t && t < c) threads = null;
        string? layout = CpuLayout?.Trim();
        if (layout is null || layout.Length > 16 || !System.Text.RegularExpressions.Regex.IsMatch(layout, @"^[1-9][0-9]{0,2}(\+[1-9][0-9]{0,2}){0,3}$")) layout = null;
        else if (cores is { } cc && layout.Split('+').Sum(int.Parse) != cc) layout = null;
        string? type = RamType?.Trim().ToUpperInvariant();
        if (type is null || !RamTypes.Contains(type)) type = null;
        var clean = new DeviceSpecs
        {
            CpuCores = cores, CpuThreads = threads, CpuLayout = layout,
            CpuMaxMhz = Within(CpuMaxMhz, 200, 10000), CpuBaseMhz = Within(CpuBaseMhz, 100, 10000),
            RamGb = Within(RamGb, 1, 4096), RamSpeedMts = Within(RamSpeedMts, 100, 20000), RamType = type, RamModules = Within(RamModules, 1, 64),
        };
        return clean.IsEmpty ? null : clean;
    }

    /// <summary>
    /// The specs from what was read. [cpu]: cores, threads and layout from the processor tables. [baseMhz]/[maxMhz]: the base clock and the
    /// highest clock seen in the run (null when Windows reports none). [ramGb]: the RAM as sold (0 unknown). [memory]: the firmware's memory
    /// table. A memory table whose module sizes add up to something Windows' own RAM total disagrees with (by more than a quarter) isn't
    /// believed at all: a table that lists memory this PC doesn't have says nothing true about it. Null when nothing is known.
    /// </summary>
    public static DeviceSpecs? Compose(CpuShape? cpu, double? baseMhz, int? maxMhz, int ramGb, SmbiosMemory? memory)
    {
        if (memory is { TotalMb: { } listed } && ramGb > 0 && !Agrees(listed, ramGb)) memory = null;
        return new DeviceSpecs
        {
            CpuCores = cpu?.Cores, CpuThreads = cpu?.Threads, CpuLayout = cpu?.Layout,
            CpuMaxMhz = maxMhz,
            CpuBaseMhz = baseMhz is { } b && b > 0 ? (int)Math.Round(b) : null,
            RamGb = ramGb > 0 ? ramGb : null,
            RamSpeedMts = memory?.SpeedMts, RamType = memory?.Type, RamModules = memory is { Modules: > 0 } m ? m.Modules : null,
        }.Clean();
    }

    /// <summary>The listed module sizes (MB) and the RAM as sold (GB) are the same memory: within a quarter either way (sold sizes round up).</summary>
    public static bool Agrees(long listedMb, int soldGb)
    {
        double ratio = listedMb / (soldGb * 1024.0);
        return ratio >= 0.75 && ratio <= 1.25;
    }

    /// <summary>This copy with the highest clock replaced (a PC's card shows the best of the runs kept on it).</summary>
    public DeviceSpecs WithMaxMhz(int? mhz) => this with { CpuMaxMhz = mhz };
}
