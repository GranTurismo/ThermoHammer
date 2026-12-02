using ThermoHammer.Api.Models;

namespace ThermoHammer.Api.Tests;

/// <summary>The lines a run earns on the board: always true, as flattering as the board allows.</summary>
public class HighlightsTests
{
    private static readonly DateTime Now = new(2026, 12, 2, 12, 0, 0, DateTimeKind.Utc);
    private static int _id = 100;

    /// <summary>A verified run of the current version; its five sections share the total equally.</summary>
    private static BenchmarkRun Run(string model, int total, OsPlatform os = OsPlatform.Android, string maker = "Xiaomi",
        string? soc = null, double daysAgo = 30, Action<BenchmarkRun>? tweak = null)
    {
        int part = total / 5;
        var r = new BenchmarkRun
        {
            Id = ++_id, Hash = "h", BenchmarkVersion = BenchmarkScoring.CurrentVersion, DeviceManufacturer = maker,
            DeviceModel = model, Os = os, OsVersion = "16", SocModel = soc, CreatedAt = Now.AddDays(-daysAgo),
            CpuScore = part, MemScore = part, Score = part, UxScore = part, AiScore = total - 4 * part, TotalScore = total,
        };
        tweak?.Invoke(r);
        return r;
    }

    private static List<string> Lines(BenchmarkRun run, IEnumerable<BenchmarkRun> board, int max = 8) =>
        Highlights.For(run, board.Append(run).ToList(), Now, max).Select(h => h.Text).ToList();

    /// <summary>[n] other Android phones from other makers, scoring 1000, 2000, …</summary>
    private static List<BenchmarkRun> Field(int n) =>
        Enumerable.Range(1, n).Select(i => Run($"Phone {i}", i * 1000, maker: $"Maker{i}")).ToList();

    [Fact]
    public void TheTopPhoneIsTheFastestPhoneTestedAndNotAlsoTheFastestAndroidPhone()
    {
        var me = Run("Galaxy S26", 50_000, maker: "Samsung");
        var lines = Lines(me, Field(12));
        Assert.Equal("The fastest phone tested", lines[0]);
        // the narrower group repeats it: left out
        Assert.DoesNotContain("The fastest Android phone tested", lines);
    }

    [Fact]
    public void SecondAndThirdPlacesAreNamedInABigEnoughGroup()
    {
        var field = Field(12);
        Assert.Equal("The 2nd fastest phone tested", Lines(Run("Mine", 11_500, maker: "Me"), field)[0]);
        Assert.Equal("The 3rd fastest phone tested", Lines(Run("Mine", 10_500, maker: "Me"), field)[0]);
        // with three others, 2nd place isn't worth a line
        Assert.DoesNotContain(Lines(Run("Mine", 2_500, maker: "Me"), Field(3)), l => l.Contains("2nd"));
    }

    [Fact]
    public void APercentageNeedsTenOthersRoundsDownAndIgnoresTies()
    {
        var field = Field(12);
        // beats 1000…8000 (8 of 12): 66.7% → 66%
        Assert.Contains("Faster than 66% of phones tested", Lines(Run("Mine", 8_500, maker: "Me"), field));
        // a tie with 8000 doesn't count as beating it: 7 of 12 → 58%
        Assert.Contains("Faster than 58% of phones tested", Lines(Run("Mine", 8_000, maker: "Me"), field));
        // fewer than half: no percentage
        Assert.DoesNotContain(Lines(Run("Mine", 5_500, maker: "Me"), field), l => l.StartsWith("Faster than 4"));
    }

    [Fact]
    public void ASmallGroupSaysMostInsteadOfAPercentage()
    {
        var field = new[] { Run("Redmi A", 1000, soc: "MT6789"), Run("Redmi B", 2000, soc: "MT6789"),
            Run("Redmi C", 9000, soc: "MT6789"), Run("Other", 50_000, maker: "Samsung") };
        var lines = Lines(Run("Mine", 5000, maker: "Infinix", soc: "MT6789"), field);
        Assert.Contains("Faster than most Helio G99 phones tested", lines);
    }

    [Fact]
    public void ABrandOrChipCrownShowsWhenTheBoardHasNone()
    {
        var field = Field(12).Append(Run("Xiaomi 11T", 3000)).Append(Run("Redmi A3", 1500)).ToList();
        var lines = Lines(Run("Xiaomi 17T Pro", 4000, soc: "MT6993"), field);
        Assert.Contains("The fastest Xiaomi phone tested", lines);
    }

    [Fact]
    public void OtherModelsCountWithTheirBestRunOnly()
    {
        // "Phone 1" scored 1,000 and later 9,500: it counts as 9,500, so 8,500 beats 7 of the 12 models, not 8
        var field = Field(12).Append(Run("Phone 1", 9500, maker: "Maker1")).ToList();
        var lines = Lines(Run("Mine", 8500, maker: "Me"), field);
        Assert.Contains("Faster than 58% of phones tested", lines);
    }

    [Fact]
    public void ASlowPhoneStillWinsInASectionOrAgainstAFamousName()
    {
        var iphone = Run("iPhone 14", 30_000, OsPlatform.iOS, "Apple", tweak: r => r.MemScore = 1000);
        var field = Field(10).Append(iphone).ToList();
        // total 2,500 beats almost nobody, but its memory (6,000) beats the iPhone's 1,000
        var me = Run("Redmi A3", 2500, tweak: r => r.MemScore = 6000);
        var lines = Lines(me, field);
        Assert.Contains("Beats the iPhone 14 in memory and storage", lines);
    }

    [Fact]
    public void PhonesAreNotMatchedAgainstMacsInATest()
    {
        var mac = Run("Mac (M4)", 64_000, OsPlatform.macOS, "Apple", tweak: r => r.AiScore = 10);
        var lines = Lines(Run("Galaxy A15 5G", 8000, maker: "Samsung"), Field(3).Append(mac));
        Assert.DoesNotContain(lines, l => l.Contains("Mac"));
    }

    [Fact]
    public void TheFirstOfItsModelSaysSo()
    {
        var lines = Lines(Run("vivo 1901", 500, maker: "vivo"), Field(5));
        Assert.Contains("The first vivo 1901 on the leaderboard", lines);
        // a later run of a model that is already there is not the first
        var earlier = Run("vivo 1901", 400, maker: "vivo", daysAgo: 40);
        Assert.DoesNotContain("The first vivo 1901 on the leaderboard", Lines(Run("vivo 1901", 500, maker: "vivo"), Field(5).Append(earlier)));
    }

    [Fact]
    public void TheFastestOfItsModel()
    {
        var mine = Run("Xiaomi 11T", 17_000);
        var lines = Lines(mine, Field(3).Append(Run("Xiaomi 11T", 16_000)));
        Assert.Contains("The fastest Xiaomi 11T tested", lines);
    }

    [Fact]
    public void ThisWeekOnlyWhenItSaysMoreThanTheWholeBoard()
    {
        // the board's best is old; this week this phone beats every newer one
        var field = Field(12);
        field.Add(Run("New A", 3000, maker: "A", daysAgo: 2));
        field.Add(Run("New B", 2000, maker: "B", daysAgo: 1));
        var lines = Lines(Run("Mine", 5500, maker: "Me", daysAgo: 0), field);
        Assert.Contains("The fastest phone tested this week", lines);
        // a run from a month ago gets no "this week"
        Assert.DoesNotContain(Lines(Run("Mine", 5500, maker: "Me", daysAgo: 30), field), l => l.Contains("this week"));
    }

    [Fact]
    public void AtMostThreeOnePerKindBestFirst()
    {
        var all = Highlights.For(Run("Galaxy S26", 50_000, maker: "Samsung"), Field(12), Now);
        Assert.InRange(all.Count, 1, Highlights.Max);
        Assert.Equal(all.Count, all.Select(h => h.Kind).Distinct().Count());
        Assert.Equal(all.OrderByDescending(h => h.Value).Select(h => h.Text), all.Select(h => h.Text));
    }

    [Fact]
    public void ARunOffTheBoardHasNoLines()
    {
        Assert.Empty(Highlights.For(Run("Mine", 9000, tweak: r => r.ValidityFlags = 2), Field(5), Now));
        Assert.Empty(Highlights.For(Run("Mine", 9000, tweak: r => r.BenchmarkVersion = 4), Field(5), Now));
    }

    [Fact]
    public void MacsAndPcsCompareAsDevicesAndWithTheirOwnKind()
    {
        var m5 = Run("Mac (M5)", 82_000, OsPlatform.macOS, "Apple");
        var lines = Lines(m5, Field(5).Append(Run("Mac (M4)", 64_000, OsPlatform.macOS, "Apple")));
        Assert.Equal("The fastest device tested", lines[0]);
        Assert.Contains("Faster than the Mac (M4)", lines);
        Assert.DoesNotContain(lines, l => l.Contains("phone"));
    }

    [Theory]
    [InlineData("The fastest phone tested", "the fastest phone tested")]
    [InlineData("Faster than 82% of phones tested", "faster than 82% of phones tested")]
    [InlineData("GPU wins", "GPU wins")]
    public void InlineDropsTheCapitalButKeepsAcronyms(string text, string inline) =>
        Assert.Equal(inline, Highlights.InlineOf(text));

    [Theory]
    [InlineData("Redmi Note 13 Pro", "Redmi Note 13 Pros")]
    [InlineData("iPhone 15 Pro Max", "iPhone 15 Pro Maxes")]
    [InlineData("Galaxy S26", "Galaxy S26s")]
    [InlineData("Mac (M5)", "Mac (M5) units")]
    public void ModelPlurals(string model, string plural) => Assert.Equal(plural, Highlights.Plural(model));

    [Theory]
    [InlineData("INFINIX", "Infinix")]
    [InlineData("HONOR", "HONOR")]
    [InlineData("OPPO", "OPPO")]
    [InlineData("Vivo", "vivo")]
    [InlineData("Samsung", "Samsung")]
    public void BrandNames(string maker, string brand) => Assert.Equal(brand, Highlights.Brand(maker));

    [Fact]
    public void ChipsByTheirNames()
    {
        Assert.Equal("Helio G99", Highlights.Chip("MT6789"));
        Assert.Equal("MT6765", Highlights.Chip("MT6765"));
        Assert.Null(Highlights.Chip("None"));
        Assert.Null(Highlights.Chip(" "));
    }
}

/// <summary>A challenge answered: the good news first, and nothing that isn't so.</summary>
public class DuelTests
{
    private static BenchmarkRun Run(string model, int cpu, int mem, int gpu, int ux, int ai) => new()
    {
        Id = model.Length, Hash = "h", BenchmarkVersion = BenchmarkScoring.CurrentVersion, DeviceManufacturer = "X",
        DeviceModel = model, OsVersion = "16", CpuScore = cpu, MemScore = mem, Score = gpu, UxScore = ux, AiScore = ai,
        TotalScore = cpu + mem + gpu + ux + ai,
    };

    [Fact]
    public void AWinNamesTheMarginAndTheSectionsWon()
    {
        var d = Duel.Of(Run("Pixel 9", 6000, 6000, 7000, 6000, 6245), Run("Galaxy A55", 5000, 6000, 5000, 6000, 6001));
        Assert.True(d.Won);
        Assert.Equal("You beat the Galaxy A55 by 11%", d.Headline);
        Assert.Equal("31,245 to 28,001. Faster in CPU speed, graphics and AI.", d.Detail);
        Assert.Equal(5, d.Sections.Count);
    }

    [Fact]
    public void ALossLeadsWithTheSectionThatWon()
    {
        var d = Duel.Of(Run("Redmi", 3000, 3000, 6000, 3000, 3000), Run("Galaxy S26", 9000, 9000, 5000, 9000, 9000));
        Assert.False(d.Won);
        Assert.Equal("You beat the Galaxy S26 in graphics by 20%", d.Headline);
        Assert.Equal("Overall the Galaxy S26 leads, 41,000 to 18,000.", d.Detail);
    }

    [Fact]
    public void ALossEverywhereNamesTheClosestSection()
    {
        var d = Duel.Of(Run("Redmi", 1000, 4500, 1000, 1000, 1000), Run("Galaxy S26", 9000, 5000, 9000, 9000, 9000));
        Assert.Equal("The Galaxy S26 wins this round", d.Headline);
        Assert.Equal("41,000 to 8,500. Your closest section: memory and storage, within 10%.", d.Detail);
    }

    [Fact]
    public void WithinOnePercentIsATie()
    {
        var d = Duel.Of(Run("A", 2000, 2000, 2000, 2000, 2010), Run("B", 2000, 2000, 2000, 2000, 2000));
        Assert.Null(d.Won);
        Assert.Equal("Dead even with the B", d.Headline);
    }

    [Fact]
    public void TheChallengerHearsHowItWent()
    {
        var mine = Run("Galaxy A55", 5000, 6000, 5000, 6000, 6001);
        var theirs = Run("Pixel 9", 6000, 6000, 7000, 6000, 6245);
        var a = Duel.Answer(theirs, mine);
        Assert.False(a.ChallengerWon);
        Assert.Equal("The Pixel 9 took your challenge and won: 31,245 to your 28,001. Rematch?", a.Text);
        var b = Duel.Answer(mine, theirs);
        Assert.Equal("The Galaxy A55 took your challenge: 28,001 to your 31,245. You win by 11%.", b.Text);
    }
}
