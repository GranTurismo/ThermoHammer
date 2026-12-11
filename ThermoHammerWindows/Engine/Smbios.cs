using System.Buffers.Binary;

namespace ThermoHammer.Engine;

// ─────────────────────────────────────────────────────────────────────────────
// SMBIOS MEMORY — the firmware's list of memory devices (Type 17 structures of the
// SMBIOS table, DMTF DSP0134 §7.18), read as the 'RSMB' firmware table
// (GetSystemFirmwareTable: no admin rights, no WMI). Offsets and rules follow the
// spec and were checked against dmidecode's dmi_decode (case 17) and the Linux
// kernel (dmi_scan.c save_mem_devices, edac/ghes_edac.c memdev_dmi_entry).
// Pure: bytes in, a small record out; a missing, short or garbled table gives
// nulls and never throws. No Windows calls here, so the unit tests build tables.
// ─────────────────────────────────────────────────────────────────────────────

/// <summary>
/// One Type 17 structure as read. [SizeKb]: null when unknown (or empty, see [Populated]). [Speed] is the module's maximum capable speed (offset
/// 15h), [ConfiguredSpeed] the speed it runs at (offset 20h, SMBIOS 2.7+), both in MT/s, null when the firmware says unknown or has no such field.
/// </summary>
public sealed record MemoryDevice(bool Populated, long? SizeKb, byte TypeCode, int? Speed, int? ConfiguredSpeed);

/// <summary>What the memory table says about this PC's memory: the type (as the server names it), the speed it runs at, the populated modules, and the sizes' total.</summary>
public sealed record SmbiosMemory(string? Type, int? SpeedMts, int Modules, long? TotalMb);

public static class Smbios
{
    /// <summary>GetSystemFirmwareTable's provider signature 'RSMB' (the characters read as one DWORD).</summary>
    public const uint RawSmbiosProvider = 'R' << 24 | 'S' << 16 | 'M' << 8 | 'B';

    private const int HeaderBytes = 8;   // RawSMBIOSData: Used20CallingMethod, major, minor, DmiRevision (BYTEs), Length (DWORD), then the structures
    private const int MemoryDeviceType = 17, EndOfTable = 127;

    private static ushort U16(byte[] b, int at) => BinaryPrimitives.ReadUInt16LittleEndian(b.AsSpan(at, 2));
    private static uint U32(byte[] b, int at) => BinaryPrimitives.ReadUInt32LittleEndian(b.AsSpan(at, 4));

    /// <summary>
    /// The Type 17 structures of a RawSMBIOSData blob, in table order; null when it isn't a table (null, shorter than its header, no length).
    /// The walk is dmidecode's: a structure is its formatted area (the length at offset 1) and a string set ended by two NULs; a length under 4
    /// or a structure that doesn't fit in the table stops it (the rest can't be located), as does the end-of-table structure (Type 127).
    /// </summary>
    public static List<MemoryDevice>? MemoryDevices(byte[]? raw)
    {
        try
        {
            if (raw is null || raw.Length < HeaderBytes + 4) return null;
            long declared = U32(raw, 4);
            if (declared == 0) return null;
            int end = (int)Math.Min(raw.Length, HeaderBytes + declared);   // a length that claims more than came back: what came back
            var devices = new List<MemoryDevice>();
            int pos = HeaderBytes;
            while (pos + 4 <= end)
            {
                byte type = raw[pos], length = raw[pos + 1];
                if (length < 4) break;
                int next = pos + length;
                while (next + 1 < end && (raw[next] != 0 || raw[next + 1] != 0)) next++;
                next += 2;
                if (next > end) break;
                if (type == EndOfTable) break;
                if (type == MemoryDeviceType && Device(raw, pos, length) is { } d) devices.Add(d);
                pos = next;
            }
            return devices;
        }
        catch (Exception) { return null; }
    }

    /// <summary>One Type 17 structure at [at] with the given formatted length; null when it is too short to say even its size and type (Linux wants 13h bytes).</summary>
    private static MemoryDevice? Device(byte[] b, int at, int length)
    {
        if (length < 0x13) return null;
        ushort size = U16(b, at + 0x0C);
        if (size == 0) return new MemoryDevice(false, 0, b[at + 0x12], null, null);   // 0: nothing in the socket
        long? kb;
        if (size == 0xFFFF) kb = null;                                                  // unknown
        else if (size == 0x7FFF && length >= 0x20)                                      // 32 GB - 1 MB or more: the DWORD at 1Ch, in MB
            kb = (U32(b, at + 0x1C) & 0x7FFFFFFF) is > 0 and var mb ? mb * 1024L : null;
        else kb = (size & 0x8000) != 0 ? size & 0x7FFF : (size & 0x7FFF) * 1024L;      // bit 15: kilobytes, else megabytes
        return new MemoryDevice(true, kb, b[at + 0x12],
            length >= 0x17 ? Speed(U16(b, at + 0x15), length >= 0x5C ? U32(b, at + 0x54) : 0) : null,
            length >= 0x22 ? Speed(U16(b, at + 0x20), length >= 0x5C ? U32(b, at + 0x58) : 0) : null);
    }

    /// <summary>A speed field in MT/s: 0 is unknown; FFFFh means "65,535 or more, see the extended DWORD" (SMBIOS 3.3+), which is 0 when there is none.</summary>
    private static int? Speed(ushort word, uint extended) =>
        word == 0xFFFF ? ((int)(extended & 0x7FFFFFFF) is > 0 and var e ? e : null) : word == 0 ? null : word;

    /// <summary>
    /// The SMBIOS memory type as the server names it. The "X" variants have no code (LPDDR4X reports as LPDDR4, LPDDR5X as LPDDR5); LPDDR
    /// (1Bh) and LPDDR2 (1Ch), DDR, DDR2 and the rest are older or other memory the server has no name for: null.
    /// </summary>
    public static string? TypeName(byte code) => code switch
    {
        0x18 => "DDR3", 0x1A => "DDR4", 0x1D => "LPDDR3", 0x1E => "LPDDR4", 0x22 => "DDR5", 0x23 => "LPDDR5", _ => null,
    };

    /// <summary>
    /// The speeds a type is really sold at, in MT/s. Older firmware (SMBIOS before 3.0) says "MHz" in this field, and a board that reported
    /// the memory clock instead of the transfer rate would put DDR4-3200 at 1600: a value below what any module of the type runs at is such a
    /// clock (or garbage) and is not reported, never doubled. The top is where overclocked memory ends.
    /// </summary>
    private static readonly Dictionary<string, (int min, int max)> SpeedWindow = new()
    {
        ["DDR3"] = (1066, 3000), ["DDR4"] = (1600, 6000), ["DDR5"] = (3200, 12000),
        ["LPDDR3"] = (1066, 2400), ["LPDDR4"] = (2133, 4800), ["LPDDR5"] = (4800, 10700),
    };

    /// <summary>Flash, ROM and the like are Type 17 devices too on a few boards, but not the PC's memory: not counted.</summary>
    private static bool IsMainMemory(byte code) => code is not (0x08 or 0x09 or 0x0A or 0x0B or 0x0C or 0x1F);

    /// <summary>
    /// What the devices say together: only populated memory counts. The type is the most common one the devices name; the speed the most common
    /// among the modules of that type (the lower when two are equally common: a set runs at its slowest), each module's configured speed, or its
    /// maximum capable speed when the firmware gives no configured one. Null when no populated memory is listed.
    /// </summary>
    public static SmbiosMemory? Summarize(IReadOnlyList<MemoryDevice>? devices)
    {
        var memory = devices?.Where(d => d.Populated && IsMainMemory(d.TypeCode)).ToList();
        if (memory is null || memory.Count == 0) return null;
        string? type = memory.Select(d => TypeName(d.TypeCode)).Where(t => t != null).GroupBy(t => t)
            .OrderByDescending(g => g.Count()).Select(g => g.Key).FirstOrDefault();
        int? speed = null;
        if (type != null && SpeedWindow.TryGetValue(type, out var window))
            speed = memory.Where(d => TypeName(d.TypeCode) == type).Select(d => d.ConfiguredSpeed ?? d.Speed)
                .Where(s => s is { } v && v >= window.min && v <= window.max).GroupBy(s => s!.Value)
                .OrderByDescending(g => g.Count()).ThenBy(g => g.Key).Select(g => (int?)g.Key).FirstOrDefault();
        long? total = memory.All(d => d.SizeKb != null) ? memory.Sum(d => d.SizeKb!.Value) / 1024 : null;
        return new SmbiosMemory(type, speed, memory.Count, total);
    }

    /// <summary>The memory table of a RawSMBIOSData blob; null when it has none or isn't one.</summary>
    public static SmbiosMemory? Memory(byte[]? raw) => Summarize(MemoryDevices(raw));
}
