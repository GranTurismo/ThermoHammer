using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using ThermoHammer.Api.Models;

namespace ThermoHammer.Api.Tests;

/// <summary>What a device is made of (cores, clocks, RAM): what is kept, what is dropped, and how it reads on a run page.</summary>
public class DeviceSpecsTests
{
    private static DeviceSpecs Full() => new()
    {
        CpuCores = 12, CpuThreads = 20, CpuLayout = "8+4", CpuMaxMhz = 5000, CpuBaseMhz = 3600,
        RamGb = 32, RamSpeedMts = 6000, RamType = "DDR5", RamModules = 2,
    };

    [Fact]
    public void AReadingThatCanBeRealIsKeptAsItIs()
    {
        var clean = Full().Clean()!;
        Assert.Equal(12, clean.CpuCores);
        Assert.Equal(20, clean.CpuThreads);
        Assert.Equal("8+4", clean.CpuLayout);
        Assert.Equal(5000, clean.CpuMaxMhz);
        Assert.Equal(3600, clean.CpuBaseMhz);
        Assert.Equal(32, clean.RamGb);
        Assert.Equal(6000, clean.RamSpeedMts);
        Assert.Equal("DDR5", clean.RamType);
        Assert.Equal(2, clean.RamModules);
    }

    [Fact]
    public void ValuesThatCannotBeHardwareAreDroppedAndTheRestStays()
    {
        var clean = new DeviceSpecs
        {
            CpuCores = 0, CpuThreads = 5000, CpuLayout = "8+;DROP TABLE", CpuMaxMhz = 99999, CpuBaseMhz = -5,
            RamGb = 24, RamSpeedMts = 7, RamType = "HBM9", RamModules = 400,
        }.Clean()!;
        Assert.Null(clean.CpuCores);
        Assert.Null(clean.CpuThreads);
        Assert.Null(clean.CpuLayout);
        Assert.Null(clean.CpuMaxMhz);
        Assert.Null(clean.CpuBaseMhz);
        Assert.Equal(24, clean.RamGb);
        Assert.Null(clean.RamSpeedMts);
        Assert.Null(clean.RamType);
        Assert.Null(clean.RamModules);
    }

    [Fact]
    public void NothingSentOrNothingUsableIsNothingStored()
    {
        Assert.Null(new DeviceSpecs().Clean());
        Assert.Null(new DeviceSpecs { CpuCores = 0, RamGb = -1, RamType = "x" }.Clean());
    }

    [Fact]
    public void FewerThreadsThanCoresAndALayoutThatDoesNotAddUpAreDropped()
    {
        var a = new DeviceSpecs { CpuCores = 8, CpuThreads = 4 }.Clean()!;
        Assert.Equal(8, a.CpuCores);
        Assert.Null(a.CpuThreads);
        var b = new DeviceSpecs { CpuCores = 8, CpuLayout = "1+3+3" }.Clean()!;
        Assert.Null(b.CpuLayout);
        // with no core count to check against, a well-formed layout is kept
        Assert.Equal("1+3+4", new DeviceSpecs { CpuLayout = "1+3+4" }.Clean()!.CpuLayout);
    }

    [Fact]
    public void RamTypeIsReadCaseInsensitively()
    {
        Assert.Equal("LPDDR5X", new DeviceSpecs { RamType = " lpddr5x " }.Clean()!.RamType);
    }

    [Fact]
    public void ARunPageReadsInPlainWords()
    {
        var rows = Full().Rows().ToDictionary(r => r.Label, r => r.Value);
        Assert.Equal("12 cores (8 + 4) · 20 threads", rows["Cores"]);
        Assert.Equal("5.00 GHz", rows["Max clock"]);
        Assert.Equal("3.60 GHz", rows["Base clock"]);
        Assert.Equal("32 GB DDR5-6000 · 2 sticks", rows["RAM"]);
    }

    [Fact]
    public void APhoneShowsWhatItsOsGaveAndNothingElse()
    {
        var rows = new DeviceSpecs { CpuCores = 8, CpuLayout = "1+3+4", CpuMaxMhz = 3300, RamGb = 12 }.Rows().ToDictionary(r => r.Label, r => r.Value);
        Assert.Equal("8 cores (1 + 3 + 4)", rows["Cores"]);
        Assert.Equal("3.30 GHz", rows["Max clock"]);
        Assert.Equal("12 GB", rows["RAM"]);
        Assert.False(rows.ContainsKey("Base clock"));
    }

    [Fact]
    public void ThreadsAreOnlySaidWhenTheyDifferFromTheCores()
    {
        Assert.Equal("8 cores", new DeviceSpecs { CpuCores = 8, CpuThreads = 8 }.Rows().Single(r => r.Label == "Cores").Value);
        Assert.Equal("6 cores · 12 threads", new DeviceSpecs { CpuCores = 6, CpuThreads = 12 }.Rows().Single(r => r.Label == "Cores").Value);
        Assert.Equal("16 threads", new DeviceSpecs { CpuThreads = 16 }.Rows().Single(r => r.Label == "Cores").Value);
    }

    [Fact]
    public void SolderedMemoryDoesNotCountSticks()
    {
        var ram = new DeviceSpecs { RamGb = 16, RamType = "LPDDR5X", RamSpeedMts = 8533, RamModules = 8 }.Rows().Single(r => r.Label == "RAM");
        Assert.Equal("16 GB LPDDR5X-8533", ram.Value);
        Assert.Equal("1 stick", new DeviceSpecs { RamGb = 8, RamType = "DDR4", RamModules = 1 }.Rows().Single().Value.Split(" · ")[1].Replace("1 stick", "1 stick"));
    }

    [Fact]
    public void ARunWithNoSpecsHasNoRows() => Assert.Empty(new DeviceSpecs().Rows());
}

/// <summary>The specs through POST /benchmark and GET /benchmark/{id}, on an in-memory database.</summary>
public class DeviceSpecsEndpointTests : IClassFixture<WebApplicationFactory<Program>>
{
    private readonly WebApplicationFactory<Program> _factory;

    public DeviceSpecsEndpointTests(WebApplicationFactory<Program> factory)
    {
        string name = "specs-" + Guid.NewGuid();
        _factory = factory.WithWebHostBuilder(b =>
        {
            b.UseSetting("ConnectionStrings:DefaultConnection", "unused: the tests replace the database");
            b.ConfigureTestServices(s =>
            {
                s.RemoveAll<DbContextOptions<ThermoDbContext>>();
                s.RemoveAll<IDbContextOptionsConfiguration<ThermoDbContext>>();
                s.AddDbContext<ThermoDbContext>(o => o.UseInMemoryDatabase(name));
            });
        });
    }

    private static BenchmarkRequest Mac(Action<BenchmarkRequest>? tweak = null) => BenchmarkMappingTests.Request(r =>
    {
        (r.Os, r.DeviceManufacturer, r.DeviceModel, r.GpuName) = (OsPlatform.macOS, "Apple", "Mac (M5)", "Apple M5");
        tweak?.Invoke(r);
    });

    private static async Task<JsonElement> Send(HttpClient client, BenchmarkRequest r)
    {
        var session = (await (await client.PostAsync("/session", null)).Content.ReadFromJsonAsync<ThermoSession>())!;
        r.SessionId = session.Id;
        r.Hash = BenchmarkMappingTests.Sign(session.EncryptionKey, r);
        var response = await client.PostAsJsonAsync("/benchmark", r);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        return JsonDocument.Parse(await response.Content.ReadAsStringAsync()).RootElement;
    }

    private static async Task<JsonElement> Detail(HttpClient client, int id)
    {
        var response = await client.GetAsync($"/benchmark/{id}");
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        return JsonDocument.Parse(await response.Content.ReadAsStringAsync()).RootElement;
    }

    [Fact]
    public async Task TheSpecsAreStoredAndShownOnTheRunPage()
    {
        var client = _factory.CreateClient();
        var sent = await Send(client, Mac(r => r.Specs = new DeviceSpecs { CpuCores = 10, CpuThreads = 10, CpuLayout = "4+6", RamGb = 24 }));
        var detail = await Detail(client, sent.GetProperty("id").GetInt32());
        Assert.Equal(10, detail.GetProperty("specs").GetProperty("cpuCores").GetInt32());
        var rows = detail.GetProperty("hardware").EnumerateArray().ToDictionary(r => r.GetProperty("label").GetString()!, r => r.GetProperty("value").GetString());
        Assert.Equal("10 cores (4 + 6)", rows["Cores"]);
        Assert.Equal("24 GB", rows["RAM"]);
    }

    [Fact]
    public async Task AnOlderAppThatSendsNoSpecsStillStoresItsRun()
    {
        var client = _factory.CreateClient();
        var sent = await Send(client, Mac(r => r.DeviceModel = "Mac (M4)"));
        var detail = await Detail(client, sent.GetProperty("id").GetInt32());
        Assert.Equal(JsonValueKind.Null, detail.GetProperty("specs").ValueKind);
        Assert.Equal(0, detail.GetProperty("hardware").GetArrayLength());
    }

    [Fact]
    public async Task NonsenseSpecsNeverCostTheRun()
    {
        var client = _factory.CreateClient();
        var sent = await Send(client, Mac(r => { r.DeviceModel = "Mac (M3)"; r.Specs = new DeviceSpecs { CpuCores = -3, RamType = "<script>", CpuMaxMhz = 1 }; }));
        var detail = await Detail(client, sent.GetProperty("id").GetInt32());
        Assert.Equal(JsonValueKind.Null, detail.GetProperty("specs").ValueKind);
    }
}
