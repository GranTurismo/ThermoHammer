using ThermoHammer.Engine;

namespace ThermoHammer.Tests;

/// <summary>The thermal zone readout: a zone that never moves is a placeholder (many boards answer 301 K = "28 °C" forever) and is not shown.</summary>
public class ZoneSensorsTests
{
    private static Dictionary<string, double> Read(params (string zone, double kelvin)[] zones) => zones.ToDictionary(z => z.zone, z => z.kelvin);

    [Fact]
    public void AZoneThatAlwaysAnswersTheSameNumberIsNeverShown()
    {
        var sensors = new ZoneSensors();
        for (int i = 0; i < 200; i++) Assert.Null(sensors.HottestC(Read(("TZ00", 301))));
    }

    [Fact]
    public void AZoneShowsOnceItHasMoved()
    {
        var sensors = new ZoneSensors();
        Assert.Null(sensors.HottestC(Read(("TZ00", 306))));
        Assert.Null(sensors.HottestC(Read(("TZ00", 306))));
        Assert.Equal(314 - 273.15, sensors.HottestC(Read(("TZ00", 314)))!.Value, 6);
        // and stays shown, also while it holds still at the new level or falls back
        Assert.Equal(314 - 273.15, sensors.HottestC(Read(("TZ00", 314)))!.Value, 6);
        Assert.Equal(306 - 273.15, sensors.HottestC(Read(("TZ00", 306)))!.Value, 6);
    }

    [Fact]
    public void AStuckZoneDoesNotHideOrOutrankARealOne()
    {
        var sensors = new ZoneSensors();
        sensors.HottestC(Read(("stuck", 350), ("cpu", 310)));
        // the stuck zone answers a number hotter than the real one, and is still left out
        Assert.Equal(318 - 273.15, sensors.HottestC(Read(("stuck", 350), ("cpu", 318)))!.Value, 6);
        Assert.Equal(318 - 273.15, sensors.HottestC(Read(("stuck", 350), ("cpu", 318)))!.Value, 6);
    }

    [Fact]
    public void ARealZoneIsTheHottestOfTheZonesThatMove()
    {
        var sensors = new ZoneSensors();
        sensors.HottestC(Read(("a", 305), ("b", 310)));
        Assert.Equal(320 - 273.15, sensors.HottestC(Read(("a", 320), ("b", 312)))!.Value, 6);
    }

    [Fact]
    public void ReadingsThatAreNotTemperaturesAreIgnored()
    {
        var sensors = new ZoneSensors();
        Assert.Null(sensors.HottestC(Read(("TZ00", 0))));
        Assert.Null(sensors.HottestC(Read(("TZ00", 0))));
        // 0 is not a first reading: the real one comes next, and moving after it counts
        Assert.Null(sensors.HottestC(Read(("TZ00", 300))));
        Assert.NotNull(sensors.HottestC(Read(("TZ00", 304))));
        Assert.Equal(304 - 273.15, sensors.HottestC(Read(("TZ00", 304), ("TZ01", 5000)))!.Value, 6);
    }

    [Fact]
    public void ReadingNoiseUnderHalfADegreeDoesNotCount()
    {
        var sensors = new ZoneSensors();
        Assert.Null(sensors.HottestC(Read(("TZ00", 301.0))));
        Assert.Null(sensors.HottestC(Read(("TZ00", 301.2))));
        Assert.Null(sensors.HottestC(Read(("TZ00", 300.8))));
        Assert.NotNull(sensors.HottestC(Read(("TZ00", 301.6))));
    }

    [Fact]
    public void ANewZoneIsJudgedFromItsOwnFirstReading()
    {
        var sensors = new ZoneSensors();
        sensors.HottestC(Read(("a", 300)));
        sensors.HottestC(Read(("a", 305)));
        // 'late' is read for the first time and is hotter than 'a', but has not moved yet: 'a' is still the answer
        Assert.Equal(305 - 273.15, sensors.HottestC(Read(("a", 305), ("late", 340)))!.Value, 6);
        Assert.Equal(305 - 273.15, sensors.HottestC(Read(("a", 305), ("late", 340)))!.Value, 6);
        Assert.Equal(341 - 273.15, sensors.HottestC(Read(("a", 305), ("late", 341)))!.Value, 6);
    }
}
