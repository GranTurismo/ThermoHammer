using System.Text.Json;
using System.Text.Json.Serialization;
using ThermoHammer.Engine;

namespace ThermoHammer.Tests;

public class ChallengeLinkTests
{
    [Theory]
    [InlineData("thermohammer://challenge/123", 123)]
    [InlineData("thermohammer://challenge/123/", 123)]
    [InlineData("thermohammer:challenge/123", 123)]          // how Windows may pass it
    [InlineData("  thermohammer://challenge/2028  ", 2028)]
    [InlineData("THERMOHAMMER://Challenge/7", 7)]            // scheme and host aren't case-sensitive
    [InlineData("thermohammer://challenge/45?utm_source=site", 45)]
    [InlineData("thermohammer://challenge/2147483647", int.MaxValue)]
    public void Accepts_challenge_links(string uri, int id) => Assert.Equal(id, ChallengeLink.Parse(uri));

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("thermohammer://run/123")]                   // another host
    [InlineData("thermohammer://challenges/123")]
    [InlineData("thermohammer://challenge/")]
    [InlineData("thermohammer://challenge/abc")]             // not a number
    [InlineData("thermohammer://challenge/12a")]
    [InlineData("thermohammer://challenge/0")]
    [InlineData("thermohammer://challenge/-5")]
    [InlineData("thermohammer://challenge/+5")]
    [InlineData("thermohammer://challenge/2147483648")]      // too big for a run id
    [InlineData("thermohammer://challenge/99999999999999999999")]
    [InlineData("thermohammer://challenge/123/456")]
    [InlineData("thermohammer://challenge//123")]
    [InlineData("https://thermohammer.gtgroup.dev/run/123/")]
    [InlineData("otherapp://challenge/123")]
    public void Rejects_anything_else(string? uri) => Assert.Null(ChallengeLink.Parse(uri));

    [Fact]
    public void Finds_the_link_among_the_arguments()
    {
        Assert.Equal(7, ChallengeLink.FromArgs(["--stay", "thermohammer:challenge/7"]));
        Assert.Equal(3, ChallengeLink.FromArgs(["thermohammer://challenge/3/", "thermohammer://challenge/4"]));
        Assert.Null(ChallengeLink.FromArgs(["--screenshot", "a.png"]));
        Assert.Null(ChallengeLink.FromArgs([]));
    }
}

public class ChallengeRulesTests
{
    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web)
    {
        DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull, IncludeFields = true,   // the app's Api.Json
    };

    [Fact]
    public void A_challenge_waits_14_days()
    {
        var at = new DateTime(2026, 12, 1, 15, 0, 0, DateTimeKind.Utc);
        var c = new PendingChallenge(2028, at);
        Assert.False(c.Expired(at));
        Assert.False(c.Expired(at.AddDays(14).AddSeconds(-1)));
        Assert.True(c.Expired(at.AddDays(14)));
        Assert.True(c.Expired(at.AddDays(30)));
    }

    [Fact]
    public void Only_a_run_finished_after_the_challenge_arrived_answers_it()
    {
        var received = new DateTime(2026, 12, 1, 15, 0, 0, DateTimeKind.Utc);
        var c = new PendingChallenge(2028, received);
        Assert.Null(Challenges.ChallengeOf(null, received));
        Assert.Equal(2028, Challenges.ChallengeOf(c, received));                    // the same moment counts
        Assert.Equal(2028, Challenges.ChallengeOf(c, received.AddMinutes(20)));
        Assert.Null(Challenges.ChallengeOf(c, received.AddSeconds(-1)));            // an older run (MY RUNS, the board)
        Assert.Null(Challenges.ChallengeOf(c, received.AddDays(-3)));
        // a record keeps this PC's local time (DateTime.Now; unspecified in older files): compared as the same instant
        Assert.Equal(2028, Challenges.ChallengeOf(c, received.AddSeconds(1).ToLocalTime()));
        Assert.Null(Challenges.ChallengeOf(c, received.AddSeconds(-1).ToLocalTime()));
        Assert.Equal(2028, Challenges.ChallengeOf(c, DateTime.SpecifyKind(received.AddSeconds(1).ToLocalTime(), DateTimeKind.Unspecified)));
        Assert.Null(Challenges.ChallengeOf(c with { RunId = 0 }, received.AddDays(1)));
    }

    [Fact]
    public void A_submit_elsewhere_tells_the_duel_in_its_status_line()
    {
        var duel = new ChallengeDuel(new RunRef(2028, "Mac (M5)", 3, 82380), false, -0.214, null, "You beat the Mac (M5) in AI by 12%", "d");
        Assert.Equal("Submitted · rank #6 · You beat the Mac (M5) in AI by 12%", Challenges.WithDuel("Submitted · rank #6", duel));
        Assert.Equal("Submitted · rank #6", Challenges.WithDuel("Submitted · rank #6", null));
        Assert.Equal("Submitted · rank #6", Challenges.WithDuel("Submitted · rank #6", duel with { Headline = " " }));
    }

    [Fact]
    public void Card_text_names_the_challenger_once_known()
    {
        Assert.Equal("Mac (M5) scored 82,380. Can your PC beat it?", Challenges.CardText(new ChallengeOpponent("Mac (M5)", 3, 82380)));
        Assert.Equal("A friend challenged you. Run the benchmark to answer.", Challenges.CardText(null));
    }

    [Fact]
    public void More_answers_are_counted_in_the_title_row()
    {
        Assert.Equal("", Challenges.MoreText(0));
        Assert.Equal("", Challenges.MoreText(1));
        Assert.Equal("+1 more", Challenges.MoreText(2));
        Assert.Equal("+4 more", Challenges.MoreText(5));
    }

    [Fact]
    public void Own_ids_are_the_submitted_runs_newest_first()
    {
        BenchmarkRecord R(int? id, int day) => new() { ServerId = id, Timestamp = new DateTime(2026, 11, day) };
        var ids = Challenges.OwnIds([R(10, 1), R(null, 2), R(30, 5), R(0, 6), R(20, 3), R(30, 4)]);
        Assert.Equal([30, 20, 10], ids);
        var many = Enumerable.Range(1, 250).Select(i => new BenchmarkRecord { ServerId = i, Timestamp = new DateTime(2026, 1, 1).AddHours(i) });
        var capped = Challenges.OwnIds(many);
        Assert.Equal(Challenges.MaxIds, capped.Count);
        Assert.Equal(250, capped[0]);
    }

    [Fact]
    public void Unseen_answers_keep_the_servers_order()
    {
        ChallengeAnswer A(int id) => new(new RunRef(id, "Pixel 9", 2, 31245), new RunRef(1, "Surface", 4, 28001), false, $"answer {id}");
        var unseen = Challenges.Unseen([A(40), A(39), A(38)], new HashSet<int> { 39 });
        Assert.Equal([40, 38], unseen.Select(a => a.Answer.Id));
        Assert.Empty(Challenges.Unseen([A(40)], new HashSet<int> { 40 }));
    }

    [Fact]
    public void Answers_are_asked_for_at_most_every_10_minutes()
    {
        var now = new DateTime(2026, 12, 2, 12, 0, 0, DateTimeKind.Utc);
        Assert.True(Challenges.ShouldPoll(null, now));
        Assert.False(Challenges.ShouldPoll(now.AddMinutes(-9), now));
        Assert.True(Challenges.ShouldPoll(now.AddMinutes(-10), now));
    }

    [Fact]
    public void Analytics_values()
    {
        Assert.Equal(-21, Challenges.MarginPct(-0.214));
        Assert.Equal(13, Challenges.MarginPct(0.125));
        Assert.Equal(0, Challenges.MarginPct(0));
        Assert.Equal(1, Challenges.WonFlag(true));
        Assert.Equal(0, Challenges.WonFlag(false));
        Assert.Equal(-1, Challenges.WonFlag(null));
    }

    [Fact]
    public void Duel_bars_are_scaled_to_the_larger_score()
    {
        var (mine, theirs) = Challenges.BarShares(4702, 13069);
        Assert.Equal(4702 / 13069.0, mine, 6);
        Assert.Equal(1, theirs);
        Assert.Equal((1.0, 0.5), Challenges.BarShares(200, 100));
        Assert.Equal((0.0, 0.0), Challenges.BarShares(0, 0));
    }

    [Fact]
    public void The_waiting_challenge_is_saved_and_read_back()
    {
        var c = new PendingChallenge(2028, new DateTime(2026, 12, 1, 15, 55, 0, DateTimeKind.Utc),
            new ChallengeOpponent("Mac (M5)", 3, 82380, new SectionScores(13069, 15000, 20000, 18000, 16311)));
        var back = JsonSerializer.Deserialize<PendingChallenge>(JsonSerializer.Serialize(c, Json), Json)!;
        Assert.Equal(c.RunId, back.RunId);
        Assert.Equal(c.ReceivedAt, back.ReceivedAt);
        Assert.Equal(DateTimeKind.Utc, back.ReceivedAt.Kind);
        Assert.Equal(c.Opponent, back.Opponent);
        // not looked up yet
        var bare = JsonSerializer.Deserialize<PendingChallenge>("""{"runId":7,"receivedAt":"2026-12-01T10:00:00Z"}""", Json)!;
        Assert.Equal(7, bare.RunId);
        Assert.Null(bare.Opponent);
    }
}

public class ChallengeApiTests
{
    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web)
    {
        DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull, IncludeFields = true,   // the app's Api.Json
    };

    [Fact]
    public void The_challenge_goes_with_the_run_but_is_not_signed()
    {
        var p = new BenchmarkPayload { BenchmarkVersion = 5, DeviceManufacturer = "Microsoft", DeviceModel = "Surface Laptop 7", OsVersion = "11 24H2", GpuName = "Adreno" };
        string canonical = p.Canonical();
        Assert.DoesNotContain("challengeOf", JsonSerializer.Serialize(p, Json));   // none waiting: left out of the body
        p.ChallengeOf = 2028;
        Assert.Equal(canonical, p.Canonical());
        Assert.Contains("\"challengeOf\":2028", JsonSerializer.Serialize(p, Json));
    }

    [Fact]
    public void Submit_answer_with_highlights_and_a_duel()
    {
        const string body = """
        {"id":2036,"score":32366,"rank":6,
         "highlights":[{"text":"The 3rd fastest Android phone tested","inline":"the 3rd fastest Android phone tested","kind":"platform"},
                       {"text":"Faster than 78% of phones tested","inline":"faster than 78% of phones tested","kind":"board"}],
         "duel":{"opponent":{"id":2028,"deviceModel":"Mac (M5)","os":3,"totalScore":82380,"createdAt":"2026-12-01T15:55:00Z"},
                 "won":false,"margin":-0.214,
                 "sections":[{"key":"cpu","title":"CPU","mine":4702,"theirs":13069},{"key":"mem","title":"MEMORY","mine":15000,"theirs":14000}],
                 "headline":"You beat the Mac (M5) in AI by 12%","detail":"Overall the Mac (M5) leads, 82,380 to 64,732."}}
        """;
        var r = JsonSerializer.Deserialize<BenchmarkSubmitResponse>(body, Json)!;
        Assert.Equal((2036, 32366, 6), (r.Id, r.Score, r.Rank));
        Assert.Equal(2, r.Highlights!.Count);
        Assert.Equal("the 3rd fastest Android phone tested", r.Highlights[0].Inline);
        Assert.Equal("Faster than 78% of phones tested", r.Highlights[1].Text);
        var d = r.Duel!;
        Assert.False(d.Won);
        Assert.Equal(-0.214, d.Margin);
        Assert.Equal(new RunRef(2028, "Mac (M5)", 3, 82380, new DateTime(2026, 12, 1, 15, 55, 0, DateTimeKind.Utc)), d.Opponent);
        Assert.Equal(new DuelSection("cpu", "CPU", 4702, 13069), d.Sections![0]);
        Assert.Equal("You beat the Mac (M5) in AI by 12%", d.Headline);
        // a tie
        Assert.Null(JsonSerializer.Deserialize<ChallengeDuel>("""{"opponent":{"id":1,"deviceModel":"X","os":2,"totalScore":1},"won":null,"margin":0.004,"headline":"h","detail":"d"}""", Json)!.Won);
    }

    [Fact]
    public void An_older_servers_submit_answer_still_reads()
    {
        var r = JsonSerializer.Deserialize<BenchmarkSubmitResponse>("""{"id":2036,"score":32366,"rank":6}""", Json)!;
        Assert.Equal(6, r.Rank);
        Assert.Null(r.Highlights);
        Assert.Null(r.Duel);
        Assert.Null(JsonSerializer.Deserialize<BenchmarkSubmitResponse>("""{"id":1,"score":2,"rank":3,"highlights":[],"duel":null}""", Json)!.Duel);
    }

    [Fact]
    public void Challenge_answers()
    {
        const string body = """
        [{"answer":{"id":2040,"deviceModel":"Pixel 9","os":2,"totalScore":31245,"createdAt":"2026-12-02T09:00:00Z"},
          "challenge":{"id":2036,"deviceModel":"Galaxy A55","os":2,"totalScore":28001,"createdAt":"2026-12-01T09:00:00Z"},
          "challengerWon":false,
          "text":"The Pixel 9 took your challenge and won: 31,245 to your 28,001. Rematch?"}]
        """;
        var a = Assert.Single(JsonSerializer.Deserialize<List<ChallengeAnswer>>(body, Json)!);
        Assert.Equal(2040, a.Answer.Id);
        Assert.Equal(2036, a.Challenge.Id);
        Assert.False(a.ChallengerWon);
        Assert.Equal("The Pixel 9 took your challenge and won: 31,245 to your 28,001. Rematch?", a.Text);
        Assert.Empty(JsonSerializer.Deserialize<List<ChallengeAnswer>>("[]", Json)!);
    }
}
