using System.Text.Json;
using System.Text.Json.Serialization;
using ThermoHammer.Engine;

namespace ThermoHammer.Tests;

/// <summary>The PC's cores: physical cores, logical processors and the layout of core types, from what Windows lists (fed synthetic cores here).</summary>
public class CpuShapeTests
{
    private static List<CoreEntry> Cores(int count, int efficiency, int threads) =>
        Enumerable.Range(0, count).Select(_ => new CoreEntry(efficiency, threads)).ToList();

    [Fact]
    public void A_hybrid_chip_8_performance_cores_with_hyper_threading_and_4_efficiency_cores()
    {
        var shape = CpuShape.Of([.. Cores(8, 1, 2), .. Cores(4, 0, 1)])!;
        Assert.Equal(new CpuShape(12, 20, "8+4"), shape);
    }

    [Fact]
    public void The_fastest_kind_comes_first_whatever_order_Windows_lists_them_in()
    {
        Assert.Equal("8+4", CpuShape.Of([.. Cores(4, 0, 1), .. Cores(8, 1, 2)])!.Layout);
        var three = CpuShape.Of([.. Cores(2, 0, 1), .. Cores(6, 1, 1), .. Cores(2, 2, 2)])!;   // low-power E, E, P (Intel Core Ultra)
        Assert.Equal(("2+6+2", 10, 12), (three.Layout, three.Cores, three.Threads));
    }

    [Fact]
    public void One_kind_of_core_is_just_its_count()
    {
        Assert.Equal(new CpuShape(8, 16, "8"), CpuShape.Of(Cores(8, 0, 2)));
        Assert.Equal(new CpuShape(12, 12, "12"), CpuShape.Of(Cores(12, 0, 1)));      // a Snapdragon X Elite: 12 cores, no SMT
        Assert.Equal(new CpuShape(1, 1, "1"), CpuShape.Of(Cores(1, 0, 1)));
    }

    [Fact]
    public void More_kinds_than_the_server_takes_leave_the_layout_out_but_keep_the_counts()
    {
        var shape = CpuShape.Of(Enumerable.Range(0, 5).Select(k => new CoreEntry(k, 1)).ToList())!;
        Assert.Equal((5, 5, null), (shape.Cores, shape.Threads, shape.Layout));
    }

    [Fact]
    public void Nothing_listed_or_a_core_without_a_logical_processor_is_no_answer()
    {
        Assert.Null(CpuShape.Of([]));
        Assert.Null(CpuShape.Of([new CoreEntry(0, 2), new CoreEntry(0, 0)]));
    }

    [Fact]
    public void The_stress_tests_clusters_still_get_their_logical_processors_per_kind_fastest_first()
    {
        Assert.Equal([16, 4], CpuShape.ThreadsPerClass([.. Cores(4, 0, 1), .. Cores(8, 1, 2)]));
        Assert.Equal([16], CpuShape.ThreadsPerClass(Cores(8, 0, 2)));
    }
}

/// <summary>
/// The firmware's memory table. The tables below were made to the SMBIOS spec (DSP0134 section 7.18) and decoded by dmidecode 3.6, built from its
/// source: its answers are in each test; one is written by SeaBIOS/QEMU, a writer that is not ours.
/// </summary>
public class SmbiosMemoryTests
{
    /// <summary>SMBIOS 3.6: 4 slots, 2 x 16 GB DDR5 (rated 6400, configured 6000), 2 empty. Made to the spec, decoded by dmidecode 3.6.</summary>
    private const string DesktopDdr5 =
        "000306004702000000180000000000000000000000000000000000000000000056656e646f7220496e632e00312e322e" +
        "330030312f30312f323032360000011b000100000000000000000000000000000000000000000000004d616b65720050" +
        "726f6475637400312e3000534e3100001017001003030300000080feff040000000000000000000000115c00110010fe" +
        "ff4000400000400900010222800000190300000002000000007017000000000000000000000000000000000000000000" +
        "0000000000000000000000000000000000000000000000000000000000000000000000000044494d4d0042414e4b2030" +
        "0056656e646f720000115c01110010feff40004000000009000102028000000003000000020000000000000000000000" +
        "000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" +
        "000000000044494d4d0042414e4b20300056656e646f720000115c02110010feff400040000040090001022280000019" +
        "030000000200000000701700000000000000000000000000000000000000000000000000000000000000000000000000" +
        "00000000000000000000000000000000000000000044494d4d0042414e4b20300056656e646f720000115c03110010fe" +
        "ff4000400000000900010202800000000300000002000000000000000000000000000000000000000000000000000000" +
        "0000000000000000000000000000000000000000000000000000000000000000000000000044494d4d0042414e4b2030" +
        "0056656e646f7200007f04ffff0000";
    /// <summary>SMBIOS 3.7: 4 x 4 GB LPDDR5 at 8533 (what a laptop with soldered LPDDR5X lists). Made to the spec, decoded by dmidecode 3.6.</summary>
    private const string LaptopLpddr5 =
        "000307005702000000180000000000000000000000000000000000000000000056656e646f7220496e632e00312e322e" +
        "330030312f30312f323032360000011b000100000000000000000000000000000000000000000000004d616b65720050" +
        "726f6475637400312e3000534e3100001017001003030300000080feff040000000000000000000000115c00110010fe" +
        "ff4000400000100900010223800055210300000002000000005521000000000000000000000000000000000000000000" +
        "000000000000000000000000000000000000000000000000000000000000000000000000004368616e6e656c30004241" +
        "4e4b20300056656e646f720000115c01110010feff400040000010090001022380005521030000000200000000552100" +
        "000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" +
        "0000000000000000004368616e6e656c310042414e4b20300056656e646f720000115c02110010feff40004000001009" +
        "000102238000552103000000020000000055210000000000000000000000000000000000000000000000000000000000" +
        "00000000000000000000000000000000000000000000000000000000004368616e6e656c320042414e4b20300056656e" +
        "646f720000115c03110010feff4000400000100900010223800055210300000002000000005521000000000000000000" +
        "000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" +
        "004368616e6e656c330042414e4b20300056656e646f7200007f04ffff0000";
    /// <summary>SMBIOS 2.6: 2 x 4 GB DDR3 at 1600, structures of 1Ch bytes (no configured speed). Made to the spec, decoded by dmidecode 3.6.</summary>
    private const string OldDdr3 =
        "00020600e700000000180000000000000000000000000000000000000000000056656e646f7220496e632e00312e322e" +
        "330030312f30312f323032360000011b000100000000000000000000000000000000000000000000004d616b65720050" +
        "726f6475637400312e3000534e3100001017001003030300000080feff020000000000000000000000111c00110010fe" +
        "ff400040000010090001021880004006030000000244494d4d0042414e4b20300056656e646f720000111c01110010fe" +
        "ff400040000010090001021880004006030000000244494d4d0042414e4b20300056656e646f7200007f04ffff0000";
    /// <summary>SMBIOS 3.8: a 64 GB module (size 7FFFh + extended size) with an extended speed (FFFFh + 70000), and a 1 MB DDR4 device sized in KB (bit 15). dmidecode 3.6 decodes 64 GB / 70000 MT/s and 1 MB.</summary>
    private const string BigModule =
        "00030800fb00000000180000000000000000000000000000000000000000000056656e646f7220496e632e00312e322e" +
        "330030312f30312f3230323600001017001003030300000080feff020000000000000000000000115c00110010feff40" +
        "004000ff7f09000102228000ffff030000000200000100ffff0000000000000000000000000000000000000000000000" +
        "000000000000000000000000000000000000000000000000000000701101007011010044494d4d0042414e4b20300056" +
        "656e646f720000112201110010feff400040000084090001021a80006009030000000200000000550844494d4d004241" +
        "4e4b20300056656e646f7200007f04ffff0000";
    /// <summary>A table written by SeaBIOS and QEMU 11.1 (a writer that is not ours): SMBIOS 2.8, 4 GB 'RAM' device at 4800 (type 07h), BIOS, system, board, chassis, processor, array and mapped-address structures. dmidecode 3.6: Size 4 GB, Type RAM, Speed 4800, Configured 4800.</summary>
    private const string QemuSeaBios =
        "00020828cc01000000180000010200e80300080000000000000000040000ffff53656142494f530072656c2d312e3137" +
        "2e302d302d676235326361383665303934642d7072656275696c742e71656d752e6f72670030342f30312f3230313400" +
        "00011b0001010203000000000000000000000000000000000006000051454d55005374616e6461726420504320286934" +
        "34304658202b20504949582c2031393936290070632d6934343066782d31312e31000003160003010102000003030302" +
        "00000000000000000051454d550070632d6934343066782d31312e310000042a00040103fe02b10f0600fdfb8b070300" +
        "0000d007d0074101ffffffffffff0000000101010200010043505520300051454d550070632d6934343066782d31312e" +
        "3100001017001001030600004000feff010000000000000000000000112800110010feffffffffff0010090001020702" +
        "00c012030000040000000000c01200000000000044494d4d20300042414e4b20300041434d4500504e2d313233000013" +
        "1f001300000000ffff2f00001001000000000000000000000000000000000000131f011300004000ffff4f0000100100" +
        "0000000000000000000000000000000000200b00200000000000000000007f04007f0000";
    private static byte[] Fixture(string hex) => Convert.FromHexString(hex);

    // ── tables built by hand, for the edges ──

    /// <summary>One structure: the formatted area (type, length, handle, zeros, then what [fill] sets) and its string set (two NULs when there are none).</summary>
    private static byte[] Structure(byte type, int length, Action<byte[]>? fill = null, params string[] strings)
    {
        var area = new byte[length];
        area[0] = type; area[1] = (byte)length; area[2] = 0x00; area[3] = 0x11;
        fill?.Invoke(area);
        var all = area.ToList();
        foreach (string s in strings) { all.AddRange(System.Text.Encoding.ASCII.GetBytes(s)); all.Add(0); }
        all.Add(0);
        if (strings.Length == 0) all.Add(0);
        return [.. all];
    }

    private static void Put(byte[] b, int at, uint value, int bytes)
    {
        if (at + bytes > b.Length) return;     // a structure too short for the field leaves it out
        for (int i = 0; i < bytes; i++) b[at + i] = (byte)(value >> (8 * i));
    }

    /// <summary>A memory device: size word, type, speed (15h), configured speed (20h) and the extended fields.</summary>
    private static byte[] Mem(ushort size = 8192, byte type = 0x1A, ushort speed = 0, ushort configured = 0, int length = 0x5C,
        uint extSize = 0, uint extSpeed = 0, uint extConfigured = 0) =>
        Structure(17, length, b =>
        {
            Put(b, 0x0C, size, 2); if (b.Length > 0x12) b[0x12] = type; Put(b, 0x15, speed, 2); Put(b, 0x1C, extSize, 4); Put(b, 0x20, configured, 2);
            Put(b, 0x54, extSpeed, 4); Put(b, 0x58, extConfigured, 4);
        }, "DIMM A1", "BANK 0", "Vendor");

    private static byte[] Blob(params byte[][] structures) => Blob(true, structures);

    /// <summary>A RawSMBIOSData: 8 bytes (method, major, minor, revision, Length) and the structures, ended by the end-of-table structure.</summary>
    private static byte[] Blob(bool end, params byte[][] structures)
    {
        var table = structures.SelectMany(s => s).Concat(end ? new byte[] { 127, 4, 0xFF, 0xFF, 0, 0 } : []).ToArray();
        return [.. new byte[] { 0, 3, 6, 0 }, .. BitConverter.GetBytes((uint)table.Length), .. table];
    }

    private static readonly byte[] Noise = Structure(1, 0x1B, null, "Maker", "Product");

    // ── the tables decoded by dmidecode ──

    [Fact]
    public void A_desktop_with_two_DDR5_sticks_in_four_slots()
    {
        // dmidecode: 4 x type 17; 16 GB DDR5 "Speed: 6400 MT/s, Configured Memory Speed: 6000 MT/s" twice; two "No Module Installed"
        var devices = Smbios.MemoryDevices(Fixture(DesktopDdr5))!;
        Assert.Equal(4, devices.Count);
        Assert.Equal(new MemoryDevice(true, 16L * 1024 * 1024, 0x22, 6400, 6000), devices[0]);
        Assert.False(devices[1].Populated);
        Assert.Equal(devices[0], devices[2]);
        // it runs at what it is configured at, not at what the module could do
        Assert.Equal(new SmbiosMemory("DDR5", 6000, 2, 32768), Smbios.Memory(Fixture(DesktopDdr5)));
    }

    [Fact]
    public void A_laptop_with_soldered_LPDDR5()
    {
        // dmidecode: 4 x "Size: 4 GB, Type: LPDDR5, Speed: 8533 MT/s, Configured Memory Speed: 8533 MT/s"
        Assert.Equal(new SmbiosMemory("LPDDR5", 8533, 4, 16384), Smbios.Memory(Fixture(LaptopLpddr5)));
    }

    [Fact]
    public void An_SMBIOS_2_6_table_has_no_configured_speed_and_the_modules_own_speed_is_used()
    {
        // dmidecode: 2 x "Size: 4 GB, Type: DDR3, Speed: 1600 MT/s" (structures of 28 bytes: no field at 20h)
        var devices = Smbios.MemoryDevices(Fixture(OldDdr3))!;
        Assert.Equal(new MemoryDevice(true, 4L * 1024 * 1024, 0x18, 1600, null), devices[0]);
        Assert.Equal(new SmbiosMemory("DDR3", 1600, 2, 8192), Smbios.Memory(Fixture(OldDdr3)));
    }

    [Fact]
    public void A_module_of_32_GB_or_more_has_its_size_in_the_extended_field_and_a_small_one_is_in_kilobytes()
    {
        // dmidecode: "Size: 64 GB ... Speed: 70000 MT/s, Configured Memory Speed: 70000 MT/s" and "Size: 1 MB" (8400h: bit 15 = KB, 400h KB)
        var devices = Smbios.MemoryDevices(Fixture(BigModule))!;
        Assert.Equal(64L * 1024 * 1024, devices[0].SizeKb);
        Assert.Equal((70000, 70000), (devices[0].Speed, devices[0].ConfiguredSpeed));   // FFFFh: the extended DWORDs at 54h and 58h
        Assert.Equal(1024, devices[1].SizeKb);
        Assert.Equal((2400, 2133), (devices[1].Speed, devices[1].ConfiguredSpeed));
        // 70000 MT/s is not a speed any DDR5 runs at: no speed, rather than that number
        Assert.Null(Smbios.Summarize(devices.Take(1).ToList())!.SpeedMts);
    }

    [Fact]
    public void A_table_written_by_SeaBIOS_and_QEMU_reads_the_same_as_dmidecode_reads_it()
    {
        // dmidecode 3.6 of this table: "Size: 4 GB, Type: RAM, Speed: 4800 MT/s, Configured Memory Speed: 4800 MT/s"
        var devices = Smbios.MemoryDevices(Fixture(QemuSeaBios))!;
        Assert.Equal([new MemoryDevice(true, 4L * 1024 * 1024, 0x07, 4800, 4800)], devices);
        // "RAM" is no DDR generation the server names: no type and so no speed, but the module is counted
        Assert.Equal(new SmbiosMemory(null, null, 1, 4096), Smbios.Summarize(devices));
    }

    // ── the fields ──

    [Fact]
    public void The_memory_types_the_server_names_and_the_ones_it_does_not()
    {
        Assert.Equal(["DDR3", "DDR4", "LPDDR3", "LPDDR4", "DDR5", "LPDDR5"],
            new byte[] { 0x18, 0x1A, 0x1D, 0x1E, 0x22, 0x23 }.Select(Smbios.TypeName));
        // LPDDR (1Bh) and LPDDR2 (1Ch) are older than anything the server lists; DDR, DDR2, DRAM, RAM, unknown, other, HBM
        Assert.All(new byte[] { 0x1B, 0x1C, 0x12, 0x13, 0x03, 0x07, 0x02, 0x01, 0x20, 0x24, 0x00, 0xFF }, c => Assert.Null(Smbios.TypeName(c)));
        // everything it names the server takes
        Assert.All(new byte[] { 0x18, 0x1A, 0x1D, 0x1E, 0x22, 0x23 }, c => Assert.Contains(Smbios.TypeName(c)!, DeviceSpecs.RamTypes));
    }

    [Fact]
    public void Sizes_empty_unknown_megabytes_kilobytes_and_extended()
    {
        var d = Smbios.MemoryDevices(Blob(Mem(size: 0), Mem(size: 0xFFFF), Mem(size: 8192), Mem(size: 0x8200), Mem(size: 0x7FFF, extSize: 0x8000), Mem(size: 0x7FFF)))!;
        Assert.Equal(new MemoryDevice(false, 0, 0x1A, null, null), d[0]);            // 0: nothing in the socket
        Assert.True(d[1].Populated); Assert.Null(d[1].SizeKb);                      // FFFFh: there, size unknown
        Assert.Equal(8L * 1024 * 1024, d[2].SizeKb);                                 // 8192 MB
        Assert.Equal(0x200, d[3].SizeKb);                                            // bit 15: 200h KB
        Assert.Equal(32768L * 1024, d[4].SizeKb);                                    // 7FFFh: the DWORD at 1Ch, in MB
        Assert.Null(d[5].SizeKb);                                                    // 7FFFh and nothing in it: unknown
    }

    [Fact]
    public void A_structure_without_the_extended_fields_gives_7FFFh_its_own_value()
    {
        // before SMBIOS 2.7 (a structure shorter than 20h) 7FFFh is 32767 MB (dmidecode, Linux)
        var d = Smbios.MemoryDevices(Blob(Mem(size: 0x7FFF, length: 0x1C)))!;
        Assert.Equal(32767L * 1024, d[0].SizeKb);
    }

    [Fact]
    public void Speeds_unknown_extended_and_fields_an_older_table_does_not_have()
    {
        var d = Smbios.MemoryDevices(Blob(
            Mem(speed: 0, configured: 0),                                          // 0: unknown
            Mem(speed: 0xFFFF, configured: 0xFFFF, extSpeed: 0x80003000, extConfigured: 12345),   // bit 31 reserved, ignored
            Mem(speed: 0xFFFF, configured: 0xFFFF),                                // extended, but nothing in it
            Mem(speed: 3200, configured: 2666, length: 0x1B),                       // 2.6: no configured speed (it would be at 20h)
            Mem(speed: 3200, configured: 2666, length: 0x15),                       // 2.1: no speed at all
            Mem(speed: 0xFFFF, configured: 0xFFFF, extSpeed: 70000, length: 0x22)))!;      // 2.7: no extended fields
        Assert.Equal((null, null), (d[0].Speed, d[0].ConfiguredSpeed));
        Assert.Equal((0x3000, 12345), (d[1].Speed, d[1].ConfiguredSpeed));
        Assert.Equal((null, null), (d[2].Speed, d[2].ConfiguredSpeed));
        Assert.Equal((3200, null), (d[3].Speed, d[3].ConfiguredSpeed));
        Assert.Equal((null, null), (d[4].Speed, d[4].ConfiguredSpeed));
        Assert.Equal((null, null), (d[5].Speed, d[5].ConfiguredSpeed));
    }

    [Fact]
    public void A_structure_too_short_to_say_its_type_is_left_out_and_one_without_a_speed_still_counts()
    {
        var d = Smbios.MemoryDevices(Blob(Mem(length: 0x12), Mem(size: 4096, length: 0x13)))!;
        Assert.Single(d);
        Assert.Equal(new MemoryDevice(true, 4096L * 1024, 0x1A, null, null), d[0]);
    }

    // ── what the devices say together ──

    private static SmbiosMemory? Summary(params byte[][] devices) => Smbios.Memory(Blob(devices));

    [Fact]
    public void Only_populated_memory_counts()
    {
        var s = Summary(Mem(size: 0), Mem(speed: 3200, configured: 3200), Mem(size: 0), Mem(speed: 3200, configured: 3200))!;
        Assert.Equal(2, s.Modules);
        Assert.Equal(16384, s.TotalMb);
        Assert.Null(Summary(Mem(size: 0), Mem(size: 0)));          // empty sockets only
        Assert.Null(Summary());                                    // no memory device at all
    }

    [Fact]
    public void Flash_and_ROM_listed_as_memory_devices_are_not_the_PCs_memory()
    {
        var s = Summary(Mem(size: 16, type: 0x09), Mem(size: 16, type: 0x08), Mem(size: 8192, type: 0x22, speed: 4800, configured: 4800))!;
        Assert.Equal(new SmbiosMemory("DDR5", 4800, 1, 8192), s);
    }

    [Fact]
    public void An_unknown_size_still_counts_as_a_module_but_the_total_is_then_unknown()
    {
        var s = Summary(Mem(size: 0xFFFF, type: 0x22, speed: 4800, configured: 4800), Mem(size: 8192, type: 0x22, speed: 4800, configured: 4800))!;
        Assert.Equal((2, null), (s.Modules, s.TotalMb));
    }

    [Fact]
    public void The_configured_speed_wins_over_the_rated_one_and_the_rated_one_stands_in_when_there_is_no_configured_one()
    {
        Assert.Equal(4800, Summary(Mem(type: 0x22, speed: 6400, configured: 4800))!.SpeedMts);    // an XMP/EXPO kit running at JEDEC speed
        Assert.Equal(6400, Summary(Mem(type: 0x22, speed: 6400, configured: 0))!.SpeedMts);
        Assert.Equal(6400, Summary(Mem(type: 0x22, speed: 6400, length: 0x1B))!.SpeedMts);
    }

    [Fact]
    public void Devices_that_disagree_the_most_common_value_wins_and_a_tie_goes_to_the_slower()
    {
        var three = Summary(Mem(type: 0x1A, configured: 2666), Mem(type: 0x1A, configured: 3200), Mem(type: 0x1A, configured: 3200), Mem(type: 0x22, configured: 4800));
        Assert.Equal(("DDR4", 3200), (three!.Type, three.SpeedMts));            // 3 of 4 are DDR4; of those, 3200 is the most common
        var tie = Summary(Mem(type: 0x1A, configured: 3200), Mem(type: 0x1A, configured: 2666))!;
        Assert.Equal(2666, tie.SpeedMts);                                         // a set runs at its slowest
        // a module that names no type or no speed does not outvote the ones that do
        var odd = Summary(Mem(type: 0x1A, configured: 3200), Mem(type: 0x02, configured: 1), Mem(type: 0x02), Mem(type: 0x1A, configured: 3200))!;
        Assert.Equal(("DDR4", 3200), (odd.Type, odd.SpeedMts));
    }

    [Fact]
    public void A_speed_below_what_the_type_is_sold_at_is_a_clock_in_MHz_and_is_not_reported()
    {
        // older firmware may say the clock (1600 MHz) for DDR4-3200: not doubled, not guessed: no speed
        Assert.Null(Summary(Mem(type: 0x1A, configured: 1200))!.SpeedMts);
        Assert.Null(Summary(Mem(type: 0x18, configured: 667))!.SpeedMts);          // DDR3-1333's clock
        Assert.Null(Summary(Mem(type: 0x22, configured: 2400))!.SpeedMts);         // DDR5-4800's clock
        Assert.Null(Summary(Mem(type: 0x1A, configured: 9000))!.SpeedMts);         // faster than any DDR4
        // the real ones
        Assert.Equal(2133, Summary(Mem(type: 0x1A, configured: 2133))!.SpeedMts);
        Assert.Equal(1600, Summary(Mem(type: 0x18, configured: 1600))!.SpeedMts);
        Assert.Equal(8533, Summary(Mem(type: 0x23, configured: 8533))!.SpeedMts);
        Assert.Equal(4267, Summary(Mem(type: 0x1E, configured: 4267))!.SpeedMts);  // LPDDR4X reports as LPDDR4
        // a type the server has no name for gets no speed (its unit is not known)
        Assert.Null(Summary(Mem(type: 0x13, configured: 800))!.SpeedMts);
    }

    // ── a table that is not one ──

    [Fact]
    public void The_end_of_table_structure_ends_the_walk()
    {
        var table = Blob(false, Mem(), [127, 4, 0xFF, 0xFF, 0, 0], Mem(size: 4096));
        Assert.Single(Smbios.MemoryDevices(table)!);
    }

    [Fact]
    public void Other_structures_and_their_strings_are_walked_over()
    {
        var table = Blob(Noise, Structure(0, 0x18, null, "A", "BB", "CCC"), Mem(size: 4096), Structure(4, 0x30, null), Mem(size: 8192), Structure(16, 0x17));
        Assert.Equal([4096L * 1024, 8192L * 1024], Smbios.MemoryDevices(table)!.Select(d => d.SizeKb!.Value));
    }

    [Fact]
    public void A_table_length_that_claims_too_much_or_too_little()
    {
        var raw = Blob(Mem(size: 4096), Mem(size: 8192));
        // shorter than what came back: the rest is not read
        var shorter = (byte[])raw.Clone();
        int firstEnd = 8 + Mem(size: 4096).Length;
        BitConverter.GetBytes((uint)firstEnd).CopyTo(shorter, 4);
        Assert.Single(Smbios.MemoryDevices(shorter)!);
        // longer than what came back: what came back is read
        var longer = (byte[])raw.Clone();
        BitConverter.GetBytes(0x7FFFFFFFu).CopyTo(longer, 4);
        Assert.Equal(2, Smbios.MemoryDevices(longer)!.Count);
        // none
        BitConverter.GetBytes(0u).CopyTo(longer, 4);
        Assert.Null(Smbios.MemoryDevices(longer));
    }

    [Fact]
    public void A_missing_short_or_garbled_table_gives_nulls_and_never_throws()
    {
        Assert.Null(Smbios.Memory(null));
        Assert.Null(Smbios.Memory([]));
        Assert.Null(Smbios.Memory(new byte[11]));
        Assert.Null(Smbios.Memory(new byte[200]));                                       // a header with no length
        Assert.Null(Smbios.Memory([0, 3, 6, 0, 0xFF, 0xFF, 0xFF, 0xFF, 17, 3, 0, 0]));  // a structure shorter than its own header: nothing after it can be found
        Assert.Empty(Smbios.MemoryDevices([0, 3, 6, 0, 4, 0, 0, 0, 17, 3, 0, 0])!);
        // a structure whose formatted area runs past the end of the table
        var cut = Blob(false, Mem(size: 4096)).Take(8 + 0x30).ToArray();
        Assert.Empty(Smbios.MemoryDevices(cut)!);
        // a string set that never ends
        var open = Blob(false, Mem(size: 4096)).SkipLast(2).ToArray();
        Assert.Empty(Smbios.MemoryDevices(open)!);
    }

    [Fact]
    public void Every_cut_of_a_real_table_and_a_thousand_corrupted_ones_never_throw()
    {
        foreach (string hex in new[] { DesktopDdr5, LaptopLpddr5, OldDdr3, BigModule, QemuSeaBios })
        {
            var table = Fixture(hex);
            for (int n = 0; n <= table.Length; n++) Smbios.Memory(table.Take(n).ToArray());    // returns null or a value, no exception
        }
        var rng = new Random(20261211);
        var original = Fixture(DesktopDdr5);
        for (int i = 0; i < 1000; i++)
        {
            var copy = (byte[])original.Clone();
            for (int k = rng.Next(1, 12); k > 0; k--) copy[rng.Next(copy.Length)] = (byte)rng.Next(256);
            var memory = Smbios.Memory(copy);
            Assert.True(memory is null || memory.Modules >= 1);
        }
        var noise = new byte[4096];
        for (int i = 0; i < 200; i++) { rng.NextBytes(noise); noise[4] = 0xFF; noise[5] = 0x0F; noise[6] = 0; noise[7] = 0; Smbios.Memory(noise); }
    }

    [Fact]
    public void The_raw_table_provider_signature_is_RSMB()
    {
        Assert.Equal(0x52534D42u, Smbios.RawSmbiosProvider);     // 'R' 'S' 'M' 'B', as GetSystemFirmwareTable takes it
    }
}

public class DeviceSpecsTests
{
    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web)
    {
        DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull, IncludeFields = true,   // the app's Api.Json
    };

    private static readonly CpuShape Hybrid = new(12, 20, "8+4");

    /// <summary>The JSON the server reads, as plain text: the serializer writes "+" as \u002B (the same string to any JSON reader), so it is read back and written compactly.</summary>
    private static string Wire(object value) => System.Text.RegularExpressions.Regex.Unescape(JsonSerializer.Serialize(value, Json));

    [Fact]
    public void The_specs_as_the_server_takes_them()
    {
        var specs = DeviceSpecs.Compose(Hybrid, 3600.4, 5000, 32, new SmbiosMemory("DDR5", 6000, 2, 32768))!;
        Assert.Equal("""{"cpuCores":12,"cpuThreads":20,"cpuLayout":"8+4","cpuMaxMhz":5000,"cpuBaseMhz":3600,"ramGb":32,"ramSpeedMts":6000,"ramType":"DDR5","ramModules":2}""",
            Wire(specs));
    }

    [Fact]
    public void What_is_not_known_is_left_out_and_nothing_known_is_no_specs()
    {
        var some = DeviceSpecs.Compose(new CpuShape(8, 16, "8"), null, null, 16, null)!;
        Assert.Equal("""{"cpuCores":8,"cpuThreads":16,"cpuLayout":"8","ramGb":16}""", Wire(some));
        Assert.Null(DeviceSpecs.Compose(null, null, null, 0, null));
        Assert.Null(DeviceSpecs.Compose(null, 0, null, 0, new SmbiosMemory(null, null, 0, null)));
        Assert.DoesNotContain("isEmpty", JsonSerializer.Serialize(some, Json), StringComparison.OrdinalIgnoreCase);
    }

    [Fact]
    public void A_value_the_server_would_drop_is_dropped_here_too()
    {
        var s = DeviceSpecs.Compose(new CpuShape(8, 4, "5+2"), 50, 20000, 5000, new SmbiosMemory("DDR2", 50, 99, null))!;
        // threads under cores, a layout that does not add up, clocks and sizes outside what hardware is, a type the server has no name for
        Assert.Null(s.CpuThreads); Assert.Null(s.CpuLayout); Assert.Null(s.CpuMaxMhz); Assert.Null(s.CpuBaseMhz); Assert.Null(s.RamGb);
        Assert.Null(s.RamSpeedMts); Assert.Null(s.RamType); Assert.Null(s.RamModules);
        Assert.Equal(8, s.CpuCores);
    }

    [Fact]
    public void A_memory_table_that_lists_memory_this_PC_does_not_have_is_not_believed()
    {
        var agree = DeviceSpecs.Compose(Hybrid, null, null, 32, new SmbiosMemory("DDR5", 6000, 2, 32768))!;
        Assert.Equal(("DDR5", 6000, 2), (agree.RamType, agree.RamSpeedMts, agree.RamModules));
        // sold sizes round up (14 GB of modules is sold as 16)
        Assert.Equal("DDR4", DeviceSpecs.Compose(Hybrid, null, null, 16, new SmbiosMemory("DDR4", 2666, 3, 14336))!.RamType);
        // listed 128 GB on a 32 GB PC, or 4 GB on a 32 GB one: nothing of the table is used, the RAM size still is
        foreach (long listed in new long[] { 131072, 4096 })
        {
            var s = DeviceSpecs.Compose(Hybrid, null, null, 32, new SmbiosMemory("DDR5", 6000, 2, listed))!;
            Assert.Equal((32, null, null, null), (s.RamGb, s.RamType, s.RamSpeedMts, s.RamModules));
        }
        // sizes the firmware does not give cannot disagree
        Assert.Equal("DDR5", DeviceSpecs.Compose(Hybrid, null, null, 32, new SmbiosMemory("DDR5", 6000, 2, null))!.RamType);
    }

    [Fact]
    public void Specs_ride_in_the_benchmark_body_when_known_and_are_absent_when_not()
    {
        var p = new BenchmarkPayload { BenchmarkVersion = 5, DeviceManufacturer = "Microsoft", DeviceModel = "Surface Laptop 7", OsVersion = "11 24H2", GpuName = "Adreno" };
        Assert.DoesNotContain("specs", JsonSerializer.Serialize(p, Json));
        p.Specs = DeviceSpecs.Compose(Hybrid, 3600, 5000, 32, new SmbiosMemory("DDR5", 6000, 2, 32768));
        Assert.Contains("\"specs\":{\"cpuCores\":12,\"cpuThreads\":20,\"cpuLayout\":\"8+4\",\"cpuMaxMhz\":5000,\"cpuBaseMhz\":3600,\"ramGb\":32," +
            "\"ramSpeedMts\":6000,\"ramType\":\"DDR5\",\"ramModules\":2}", Wire(p));
        // read as JSON (what the server does), the layout is "8+4" however it was written
        using var doc = JsonDocument.Parse(JsonSerializer.Serialize(p, Json));
        Assert.Equal("8+4", doc.RootElement.GetProperty("specs").GetProperty("cpuLayout").GetString());
    }

    [Fact]
    public void Adding_specs_does_not_change_the_signed_text_or_its_hash()
    {
        var p = new BenchmarkPayload
        {
            BenchmarkVersion = 5, DeviceManufacturer = "Microsoft", DeviceModel = "Surface Laptop 7", OsVersion = "11 24H2", GpuName = "Adreno",
            CpuMath = 61.5, CpuMulti = 301.75, MemRead = 52.31, AppVersion = "2.4.0",
        };
        string before = p.Canonical();
        string hashBefore = Convert.ToBase64String(System.Security.Cryptography.HMACSHA256.HashData("key"u8, System.Text.Encoding.UTF8.GetBytes(before)));
        p.Specs = DeviceSpecs.Compose(Hybrid, 3600, 5000, 32, new SmbiosMemory("DDR5", 6000, 2, 32768));
        Assert.NotNull(p.Specs);
        Assert.Equal(before, p.Canonical());
        Assert.Equal(hashBefore, Convert.ToBase64String(System.Security.Cryptography.HMACSHA256.HashData("key"u8, System.Text.Encoding.UTF8.GetBytes(p.Canonical()))));
        // the specs are not among the signed fields: no part of the text is one of their values
        Assert.DoesNotContain("8+4", p.Canonical());
        Assert.DoesNotContain("DDR5", p.Canonical());
    }

    [Fact]
    public void A_saved_run_keeps_its_specs_and_a_run_saved_before_them_still_loads()
    {
        var specs = DeviceSpecs.Compose(Hybrid, 3600, 5000, 32, new SmbiosMemory("DDR5", 6000, 2, 32768));
        var rec = BenchmarkRecord.From(Fixtures.Result(), "11 24H2", "26100.6584", "ThinkPad X1", specs);
        Assert.Equal(specs, rec.Specs);
        string json = JsonSerializer.Serialize(new List<BenchmarkRecord> { rec }, Json);
        Assert.Contains("\"specs\":{\"cpuCores\":12", json);
        var back = JsonSerializer.Deserialize<List<BenchmarkRecord>>(json, Json)![0];
        Assert.Equal(specs, back.Specs);
        Assert.Equal(rec.Score, back.Score);

        // a record kept by an earlier version: no "specs" at all
        var old = BenchmarkRecord.From(Fixtures.Result(), "11 24H2", "26100.6584", "ThinkPad X1");
        string oldJson = JsonSerializer.Serialize(new List<BenchmarkRecord> { old }, Json);
        Assert.DoesNotContain("specs", oldJson);
        var loaded = JsonSerializer.Deserialize<List<BenchmarkRecord>>(oldJson, Json)!;
        Assert.Single(loaded);
        Assert.Null(loaded[0].Specs);
        Assert.Equal(old.Score, loaded[0].Score);
        // and a hand-written old one
        var bare = JsonSerializer.Deserialize<BenchmarkRecord>("""{"id":"6f1e3a40-2b6d-4c55-9e0a-8d1c7f2a9b11","score":24103,"gpuName":"X","complete":true,"submitted":true,"serverId":812}""", Json)!;
        Assert.Equal((24103, 812), (bare.Score, bare.ServerId));
        Assert.Null(bare.Specs);
    }

    [Fact]
    public void The_servers_hardware_rows_read_and_an_older_server_sends_none()
    {
        const string body = """
        [{"label":"Cores","value":"12 cores (8 + 4) · 20 threads","number":12},
         {"label":"Max clock","value":"5.00 GHz","number":5.0,"better":"higher"},
         {"label":"RAM","value":"32 GB DDR5-6000 · 2 sticks","number":32}]
        """;
        var rows = JsonSerializer.Deserialize<List<SpecRow>>(body, Json)!;
        Assert.Equal(new SpecRow("Cores", "12 cores (8 + 4) · 20 threads", 12), rows[0]);
        Assert.Equal(new SpecRow("Max clock", "5.00 GHz", 5.0, "higher"), rows[1]);
        Assert.Equal("32 GB DDR5-6000 · 2 sticks", rows[2].Value);
        Assert.Null(JsonSerializer.Deserialize<List<SpecRow>>("null", Json));
    }
}

/// <summary>The specs in plain words, the server's wording (DeviceSpecs.Rows() on the server).</summary>
public class SpecsTextTests
{
    private static string? Row(DeviceSpecs s, string label) => SpecsText.Rows(s).FirstOrDefault(r => r.Label == label)?.Value;

    [Fact]
    public void The_examples_in_the_server_wording()
    {
        var s = new DeviceSpecs
        {
            CpuCores = 12, CpuThreads = 20, CpuLayout = "8+4", CpuMaxMhz = 5000, CpuBaseMhz = 3600,
            RamGb = 32, RamSpeedMts = 6000, RamType = "DDR5", RamModules = 2,
        };
        Assert.Equal(
            [("Cores", "12 cores (8 + 4) · 20 threads"), ("Max clock", "5.00 GHz"), ("Base clock", "3.60 GHz"), ("RAM", "32 GB DDR5-6000 · 2 sticks")],
            SpecsText.Rows(s).Select(r => (r.Label, r.Value)));
    }

    [Fact]
    public void Threads_are_left_out_when_they_are_as_many_as_the_cores()
    {
        Assert.Equal("8 cores", Row(new DeviceSpecs { CpuCores = 8, CpuThreads = 8, CpuLayout = "8" }, "Cores"));
        Assert.Equal("12 cores", Row(new DeviceSpecs { CpuCores = 12, CpuThreads = 12 }, "Cores"));
        Assert.Equal("8 cores · 16 threads", Row(new DeviceSpecs { CpuCores = 8, CpuThreads = 16, CpuLayout = "8" }, "Cores"));
        Assert.Equal("16 threads", Row(new DeviceSpecs { CpuThreads = 16 }, "Cores"));
        Assert.Equal("1 core", Row(new DeviceSpecs { CpuCores = 1, CpuThreads = 1 }, "Cores"));
        Assert.Equal("1 core · 2 threads", Row(new DeviceSpecs { CpuCores = 1, CpuThreads = 2 }, "Cores"));
        Assert.Equal("1 thread", Row(new DeviceSpecs { CpuThreads = 1 }, "Cores"));
        Assert.Equal("12 cores (8 + 4)", Row(new DeviceSpecs { CpuCores = 12, CpuThreads = 12, CpuLayout = "8+4" }, "Cores"));
        Assert.Equal("10 cores (2 + 6 + 2) · 12 threads", Row(new DeviceSpecs { CpuCores = 10, CpuThreads = 12, CpuLayout = "2+6+2" }, "Cores"));
    }

    [Fact]
    public void Soldered_memory_shows_no_stick_count_and_RAM_alone_is_just_its_size()
    {
        Assert.Equal("16 GB LPDDR5-8533", Row(new DeviceSpecs { RamGb = 16, RamType = "LPDDR5", RamSpeedMts = 8533, RamModules = 4 }, "RAM"));
        Assert.Equal("32 GB DDR5-6000 · 1 stick", Row(new DeviceSpecs { RamGb = 32, RamType = "DDR5", RamSpeedMts = 6000, RamModules = 1 }, "RAM"));
        Assert.Equal("12 GB", Row(new DeviceSpecs { RamGb = 12 }, "RAM"));
        Assert.Equal("16 GB DDR4", Row(new DeviceSpecs { RamGb = 16, RamType = "DDR4" }, "RAM"));
        Assert.Equal("16 GB 3200 MT/s", Row(new DeviceSpecs { RamGb = 16, RamSpeedMts = 3200 }, "RAM"));
    }

    [Fact]
    public void Clocks_in_gigahertz_with_two_decimals()
    {
        Assert.Equal("5.05 GHz", Row(new DeviceSpecs { CpuMaxMhz = 5050 }, "Max clock"));
        Assert.Equal("4.30 GHz", Row(new DeviceSpecs { CpuMaxMhz = 4300 }, "Max clock"));
        Assert.Equal("2.40 GHz", Row(new DeviceSpecs { CpuBaseMhz = 2400 }, "Base clock"));
        Assert.Null(Row(new DeviceSpecs { CpuBaseMhz = 2400 }, "Max clock"));
    }

    [Fact]
    public void Nothing_known_is_no_rows_and_a_value_the_board_would_drop_is_not_shown()
    {
        Assert.Empty(SpecsText.Rows(null));
        Assert.Empty(SpecsText.Rows(new DeviceSpecs()));
        Assert.Equal(["Base clock"], SpecsText.Rows(new DeviceSpecs { CpuBaseMhz = 3000, CpuMaxMhz = 50, RamGb = 0, RamType = "DDR2" }).Select(r => r.Label));
    }
}

/// <summary>The highest clock of a run: the peak of a believable sample, never one stray reading.</summary>
public class ClockPeakTests
{
    private static TelemetrySample Sample(double baseMhz, params double[] coresMhz) => new() { BaseMhz = baseMhz, CoreMhz = coresMhz };

    private static int? Peak(IEnumerable<double> fastestPerSample, double baseMhz = 3000)
    {
        var peak = new ClockPeak();
        foreach (double f in fastestPerSample) peak.Add(Sample(baseMhz, f));
        return peak.Mhz;
    }

    [Fact]
    public void The_fastest_core_counts_and_a_clock_must_be_seen_in_two_samples()
    {
        Assert.Null(new ClockPeak().Mhz);
        Assert.Null(Peak([4800]));                            // one sample: nothing confirmed
        Assert.Equal(4800, Peak([4700, 4800, 4800, 4750]));  // the clock seen twice
        Assert.Equal(4700, Peak([4000, 4750, 4700, 4300]));  // a peak held for one sample reads as the next one down: never a number seen once
    }

    [Fact]
    public void A_sample_counts_by_its_fastest_core_only()
    {
        var peak = new ClockPeak();
        peak.Add(Sample(3000, 800, 4100, 900)); peak.Add(Sample(3000, 4000, 4100, 3900)); peak.Add(Sample(3000, 1200, 900));
        Assert.Equal(4100, peak.Mhz);
    }

    [Fact]
    public void One_stray_sample_is_never_the_peak()
    {
        Assert.Equal(4200, Peak([4000, 4200, 4100, 6900, 4200, 4000]));      // one spike of the counters
        Assert.Equal(4200, Peak([6900, 4200, 4200]));
    }

    [Fact]
    public void A_reading_far_above_the_base_clock_is_a_counter_glitch_and_is_ignored()
    {
        Assert.Equal(4200, Peak([4200, 13000, 13000, 4200, 4100], baseMhz: 3000));     // 4x base = 12000
        Assert.Equal(12000, Peak([12000, 12000], baseMhz: 3000));                      // right at the limit still counts
        Assert.Null(Peak([13000, 14000], baseMhz: 3000));
    }

    [Fact]
    public void No_clocks_from_Windows_is_no_peak_and_a_new_run_starts_again()
    {
        var peak = new ClockPeak();
        for (int i = 0; i < 5; i++) peak.Add(new TelemetrySample());                       // no counters
        for (int i = 0; i < 5; i++) peak.Add(new TelemetrySample { CoreMhz = [4000, 4100] });   // no base clock: HasClocks is false
        Assert.Null(peak.Mhz);
        peak.Add(Sample(3000, 4000)); peak.Add(Sample(3000, 4100)); peak.Add(Sample(3000, 4100));
        Assert.Equal(4100, peak.Mhz);
        peak.Reset();
        Assert.Null(peak.Mhz);
        peak.Add(Sample(3000, 3000)); peak.Add(Sample(3000, 2900));
        Assert.Equal(2900, peak.Mhz);                                                      // the earlier run's clock is not kept
    }
}
