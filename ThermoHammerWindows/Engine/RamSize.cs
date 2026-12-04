namespace ThermoHammer.Engine;

/// <summary>
/// The RAM a device was sold with ("16 GB"), from what the system reports. Pure: no Windows calls.
/// Windows' usable total leaves out memory set aside for integrated graphics and firmware (often 0.5–2 GB), so
/// "total / 1e9, rounded" showed a 16 GB PC as 15 or 17 GB. The installed size from the firmware is used when it is
/// plausible; otherwise the usable size goes up to the next size devices are sold with.
/// </summary>
public static class RamSize
{
    /// <summary>Sizes phones, tablets and PCs are sold with, in GB.</summary>
    private static readonly int[] Sold = [1, 2, 3, 4, 6, 8, 10, 12, 16, 18, 20, 24, 32, 36, 48, 64, 96, 128, 192, 256];
    private const double Gib = 1073741824.0;

    /// <summary>
    /// <paramref name="totalBytes"/>: what the system can use. <paramref name="installedBytes"/>: the installed size
    /// (0 or less when unknown), ignored unless it is at least the total and at most twice it. 0 when nothing is known.
    /// </summary>
    public static int SoldGb(long totalBytes, long installedBytes = 0)
    {
        if (totalBytes <= 0) return 0;
        long bytes = installedBytes >= totalBytes && installedBytes <= totalBytes * 2 ? installedBytes : totalBytes;
        double gb = bytes / Gib;
        foreach (int s in Sold)
            if (s >= gb - 0.01) return s;
        return (int)Math.Ceiling(gb);
    }
}
