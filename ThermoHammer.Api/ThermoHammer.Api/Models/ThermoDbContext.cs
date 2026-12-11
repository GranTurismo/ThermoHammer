using Microsoft.EntityFrameworkCore;
using ThermoHammer.Api.Models;

namespace ThermoHammer.Api.Models;

public class ThermoDbContext(DbContextOptions<ThermoDbContext> options) : DbContext(options)
{
    public DbSet<ThermoSession> Sessions => Set<ThermoSession>();
    public DbSet<Hammer> Hammers => Set<Hammer>();
    public DbSet<BenchmarkRun> BenchmarkRuns => Set<BenchmarkRun>();

    /// <summary>The device specs sit in the run's own table as nullable columns Specs_CpuCores…, so a read of a run needs no join.</summary>
    private static void Specs(Microsoft.EntityFrameworkCore.Metadata.Builders.OwnedNavigationBuilder<Hammer, DeviceSpecs> b) => Limits(b);
    private static void Specs(Microsoft.EntityFrameworkCore.Metadata.Builders.OwnedNavigationBuilder<BenchmarkRun, DeviceSpecs> b) => Limits(b);

    private static void Limits<T>(Microsoft.EntityFrameworkCore.Metadata.Builders.OwnedNavigationBuilder<T, DeviceSpecs> b) where T : class
    {
        b.Property(s => s.CpuLayout).HasMaxLength(DeviceSpecs.MaxLayout);
        b.Property(s => s.RamType).HasMaxLength(DeviceSpecs.MaxRamType);
    }

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);

        modelBuilder.Entity<Hammer>()
        .HasMany(o => o.Stamps)
        .WithOne()
        .HasForeignKey(o => o.HammerId)
        .HasPrincipalKey(o => o.Id);

        modelBuilder.Entity<Hammer>().Property(o => o.SocModel).HasMaxLength(Hammer.MaxShortText);
        modelBuilder.Entity<Hammer>().Property(o => o.OsBuild).HasMaxLength(Hammer.MaxShortText);
        modelBuilder.Entity<Hammer>().Property(o => o.SecurityPatch).HasMaxLength(Hammer.MaxPatchText);
        modelBuilder.Entity<Hammer>().OwnsOne(o => o.Specs, Specs);

        modelBuilder.Entity<Hammer>()
        .HasOne(o => o.Session)
        .WithOne()
        .HasForeignKey<Hammer>(o => o.SessionId)
        .HasPrincipalKey<ThermoSession>(o => o.Id);

        var bench = modelBuilder.Entity<BenchmarkRun>();
        bench.HasOne(o => o.Session).WithMany().HasForeignKey(o => o.SessionId).OnDelete(DeleteBehavior.NoAction);
        foreach (var p in new[] { nameof(BenchmarkRun.DeviceManufacturer), nameof(BenchmarkRun.DeviceModel),
                     nameof(BenchmarkRun.OsVersion), nameof(BenchmarkRun.OsBuild), nameof(BenchmarkRun.SocModel),
                     nameof(BenchmarkRun.GpuName), nameof(BenchmarkRun.AppVersion) })
            bench.Property(p).HasMaxLength(BenchmarkRun.MaxText);
        bench.OwnsOne(o => o.Specs, Specs);
        bench.HasIndex(o => new { o.BenchmarkVersion, o.TotalScore });
        bench.HasIndex(o => o.ChallengeOf);
    }
}