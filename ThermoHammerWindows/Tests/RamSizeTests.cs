using ThermoHammer.Engine;

namespace ThermoHammer.Tests;

/// <summary>The RAM a device was sold with, from what the system reports (the same cases as Android's RamSizeTest).</summary>
public class RamSizeTests
{
    private static long Gib(double g) => (long)(g * 1073741824.0);

    [Fact] public void A16GbPcWithMemorySetAsideReads16()
    {
        Assert.Equal(16, RamSize.SoldGb(Gib(15.7)));   // showed "17 GB" (16.86e9 bytes rounded)
        Assert.Equal(16, RamSize.SoldGb(Gib(13.9)));   // 2 GB for integrated graphics: showed "15 GB"
    }

    [Fact] public void A12GbPhoneWithOver1GbSetAsideReads12() => Assert.Equal(12, RamSize.SoldGb(Gib(10.9)));

    [Fact] public void CommonSizes()
    {
        Assert.Equal(4, RamSize.SoldGb(Gib(3.6)));
        Assert.Equal(8, RamSize.SoldGb(Gib(7.3)));
        Assert.Equal(32, RamSize.SoldGb(Gib(31.2)));
        Assert.Equal(64, RamSize.SoldGb(Gib(63.4)));
    }

    [Fact] public void ExactSizeStays() => Assert.Equal(16, RamSize.SoldGb(Gib(16.0)));

    [Fact] public void InstalledSizeWinsWhenPlausible()
    {
        Assert.Equal(24, RamSize.SoldGb(Gib(15.7), Gib(24.0)));   // 24 GB PC with a big graphics share
        Assert.Equal(16, RamSize.SoldGb(Gib(15.7), Gib(16.0)));
    }

    [Fact] public void ImplausibleOrMissingInstalledSizeIsIgnored()
    {
        Assert.Equal(16, RamSize.SoldGb(Gib(15.7), 0));
        Assert.Equal(16, RamSize.SoldGb(Gib(15.7), Gib(8.0)));     // below the total
        Assert.Equal(16, RamSize.SoldGb(Gib(15.7), Gib(128.0)));   // far above it
    }

    [Fact] public void BeyondTheListRoundsUp() => Assert.Equal(300, RamSize.SoldGb(Gib(299.5)));

    [Fact] public void NothingKnownGivesZero() => Assert.Equal(0, RamSize.SoldGb(0));
}
