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

/// <summary>
/// POST /benchmark end to end on an in-memory database (never SQL Server): the app's whole submit — a session, the signed
/// run — as the apps send it. Mac runs, so no device name is looked up on the network.
/// </summary>
public class BenchmarkEndpointTests : IClassFixture<WebApplicationFactory<Program>>
{
    private readonly WebApplicationFactory<Program> _factory;

    public BenchmarkEndpointTests(WebApplicationFactory<Program> factory)
    {
        string name = "benchmark-" + Guid.NewGuid();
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

    /// <summary>One send as the apps do it: a new session, the run signed with its key.</summary>
    private static async Task<HttpResponseMessage> Send(HttpClient client, BenchmarkRequest r)
    {
        var session = (await (await client.PostAsync("/session", null)).Content.ReadFromJsonAsync<ThermoSession>())!;
        r.SessionId = session.Id;
        r.Hash = BenchmarkMappingTests.Sign(session.EncryptionKey, r);
        return await client.PostAsJsonAsync("/benchmark", r);
    }

    [Fact]
    public async Task TheSameRunSentTwiceIsStoredOnce()
    {
        using (var scope = _factory.Services.CreateScope())
            Assert.True(scope.ServiceProvider.GetRequiredService<ThermoDbContext>().Database.IsInMemory());
        var client = _factory.CreateClient();

        var first = await Send(client, Mac());
        Assert.Equal(HttpStatusCode.OK, first.StatusCode);

        // a second tap on Submit: the same run, a new session and hash
        var again = await Send(client, Mac(r => r.AppVersion = "2.1.8"));
        Assert.Equal(HttpStatusCode.Conflict, again.StatusCode);
        Assert.Contains("already on the leaderboard", await again.Content.ReadAsStringAsync());

        // the same Mac's next real run still counts, and so does another model with these numbers
        Assert.Equal(HttpStatusCode.OK, (await Send(client, Mac(r => r.CpuMulti = 17194.5))).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await Send(client, Mac(r => r.DeviceModel = "Mac (M4)"))).StatusCode);

        using var check = _factory.Services.CreateScope();
        var db = check.ServiceProvider.GetRequiredService<ThermoDbContext>();
        Assert.Equal(3, await db.BenchmarkRuns.CountAsync());
        // the refused send leaves its session open, like every other refusal
        Assert.Equal(1, await db.Sessions.CountAsync(s => s.State == SessionState.Open));
    }

    [Fact]
    public async Task AnOlderAppIsToldToUpdateNotInvalidData()
    {
        // a version 4 app signs version 4's field list (no NPU LLM fields), so its hash never matches this version's
        var old = Mac(r => r.BenchmarkVersion = 4);
        old.Hash = "signed-with-the-version-4-field-list";
        var response = await _factory.CreateClient().PostAsJsonAsync("/benchmark", old);
        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.Contains("Update ThermoHammer", await response.Content.ReadAsStringAsync());
    }

    private static async Task<JsonElement> Json(HttpResponseMessage response)
    {
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        return JsonDocument.Parse(await response.Content.ReadAsStringAsync()).RootElement;
    }

    [Fact]
    public async Task ARunAnswersAChallengeAndBothSidesSeeTheDuel()
    {
        var client = _factory.CreateClient();
        var first = await Json(await Send(client, Mac()));
        int challenge = first.GetProperty("id").GetInt32();
        // the first run on the board: the fastest device there is, at least
        Assert.True(first.GetProperty("highlights").GetArrayLength() > 0);
        Assert.Equal(JsonValueKind.Null, first.GetProperty("duel").ValueKind);

        // an M4 opens the M5's challenge and answers it
        var answer = await Json(await Send(client, Mac(r => { r.DeviceModel = "Mac (M4)"; r.Test1Fps *= 0.5; r.Test1LowFps *= 0.5; r.Test2Fps *= 0.5; r.Test2LowFps *= 0.5; r.ChallengeOf = challenge; })));
        int answerId = answer.GetProperty("id").GetInt32();
        var duel = answer.GetProperty("duel");
        Assert.Equal(challenge, duel.GetProperty("opponent").GetProperty("id").GetInt32());
        Assert.False(duel.GetProperty("won").GetBoolean());
        Assert.Contains("Mac (M5)", duel.GetProperty("headline").GetString());
        Assert.Equal(5, duel.GetProperty("sections").GetArrayLength());
        var line = answer.GetProperty("highlights")[0];
        Assert.False(string.IsNullOrEmpty(line.GetProperty("text").GetString()));
        Assert.False(string.IsNullOrEmpty(line.GetProperty("inline").GetString()));

        // the challenger's run lists the answer; the answer's page shows its duel
        var page = await Json(await client.GetAsync($"/benchmark/{challenge}"));
        Assert.Equal(answerId, page.GetProperty("answers")[0].GetProperty("answer").GetProperty("id").GetInt32());
        Assert.True(page.GetProperty("answers")[0].GetProperty("challengerWon").GetBoolean());
        var answerPage = await Json(await client.GetAsync($"/benchmark/{answerId}"));
        Assert.Equal(challenge, answerPage.GetProperty("challenge").GetProperty("opponent").GetProperty("id").GetInt32());

        // and the challenger's app finds it by its own run ids
        var answers = await Json(await client.GetAsync($"/challenge/answers?ids={challenge},12345,x"));
        Assert.Equal(1, answers.GetArrayLength());
        Assert.StartsWith("The Mac (M4) took your challenge", answers[0].GetProperty("text").GetString());
        Assert.Equal(0, (await Json(await client.GetAsync("/challenge/answers?ids="))).GetArrayLength());
    }

    [Fact]
    public async Task AChallengeOfAnUnknownRunIsIgnored()
    {
        var client = _factory.CreateClient();
        var sent = await Json(await Send(client, Mac(r => r.ChallengeOf = 98765)));
        Assert.Equal(JsonValueKind.Null, sent.GetProperty("duel").ValueKind);
        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<ThermoDbContext>();
        Assert.Null((await db.BenchmarkRuns.SingleAsync()).ChallengeOf);
    }
}
