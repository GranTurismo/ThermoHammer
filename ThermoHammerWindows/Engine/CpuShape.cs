namespace ThermoHammer.Engine;

// ─────────────────────────────────────────────────────────────────────────────
// CPU SHAPE — physical cores, logical processors and the layout of core types, worked
// out from what GetLogicalProcessorInformationEx lists (DeviceInfo walks it once and
// both the stress test's clusters and the device specs are made from that walk).
// No Windows calls here, so the unit tests feed it synthetic cores.
// ─────────────────────────────────────────────────────────────────────────────

/// <summary>One physical core as Windows lists it (RelationProcessorCore): its efficiency class (the higher, the faster kind of core) and its logical processors (2 with hyper-threading / SMT).</summary>
public readonly record struct CoreEntry(int Efficiency, int Threads);

/// <summary>Physical cores, logical processors, and physical cores per core type, fastest first: "8+4" (8 performance + 4 efficiency), "8" for one kind.</summary>
public sealed record CpuShape(int Cores, int Threads, string? Layout)
{
    /// <summary>The server takes at most four core types in a layout.</summary>
    public const int MaxKinds = 4;

    /// <summary>The logical processors of each efficiency class, fastest class first (the stress test's PERF / EFF clusters).</summary>
    public static List<int> ThreadsPerClass(IEnumerable<CoreEntry> cores) =>
        cores.GroupBy(c => c.Efficiency).OrderByDescending(g => g.Key).Select(g => g.Sum(c => c.Threads)).ToList();

    /// <summary>The shape of these cores; null for none (or a core with no logical processor: Windows' list is then not to be trusted).</summary>
    public static CpuShape? Of(IReadOnlyCollection<CoreEntry> cores)
    {
        if (cores.Count == 0 || cores.Any(c => c.Threads < 1)) return null;
        var kinds = cores.GroupBy(c => c.Efficiency).OrderByDescending(g => g.Key).Select(g => g.Count()).ToList();
        return new CpuShape(cores.Count, cores.Sum(c => c.Threads), kinds.Count <= MaxKinds ? string.Join("+", kinds) : null);
    }
}
