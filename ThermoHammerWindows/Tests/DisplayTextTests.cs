using System.Globalization;
using ThermoHammer.Engine;

namespace ThermoHammer.Tests;

/// <summary>Redesign polish A2 (Home's title for code-like model names) and A3 (number grouping with a thin gap).</summary>
public class DisplayTextTests
{
    private const char Gap = ' ';

    // ── A3: numbers ──

    [Fact]
    public void The_app_groups_with_commas_whatever_the_region()
    {
        Assert.Equal("13,800", Num.Group(13800));
        Assert.Equal("1,234,567", Num.Group(1234567));
        Assert.Equal("999", Num.Group(999));
        Assert.Equal("-12,818", Num.Group(-12818));
        Assert.Equal("13,800 points", Num.Points(13800));
        Assert.Equal("13,800", Num.Group(13799.6));
        Assert.Equal("13,800", ShareLinks.Points(13800));
        Assert.Equal("13,800 points", ResultVerdict.ScoreLine(13800));
    }

    [Theory]
    [InlineData("fr-FR")]
    [InlineData("ru-RU")]
    [InlineData("ka-GE")]
    [InlineData("pl-PL")]
    public void Space_grouping_cultures_get_the_thin_gap(string name)
    {
        var c = CultureInfo.GetCultureInfo(name);
        Assert.Equal($"13{Gap}800", Num.Group(13800, c));
        Assert.Equal($"1{Gap}234{Gap}567", Num.Group(1234567, c));
        Assert.Equal($"12{Gap}818 points", Num.Points(12818, c));
    }

    [Fact]
    public void Comma_dot_and_apostrophe_groupings_are_unchanged()
    {
        Assert.Equal("13,800", Num.Group(13800, CultureInfo.GetCultureInfo("en-US")));
        Assert.Equal("13.800", Num.Group(13800, CultureInfo.GetCultureInfo("de-DE")));
        Assert.Equal(13800.ToString("N0", CultureInfo.GetCultureInfo("de-CH")), Num.Group(13800, CultureInfo.GetCultureInfo("de-CH")));
    }

    [Fact]
    public void Only_spaces_inside_numbers_become_thin()
    {
        Assert.Equal($"13{Gap}800", Num.Thin("13 800"));
        Assert.Equal($"13{Gap}800", Num.Thin("13 800"));
        Assert.Equal($"1{Gap}234{Gap}567 pts", Num.Thin("1 234 567 pts"));
        Assert.Equal("5 min", Num.Thin("5 min"));
        Assert.Equal("2 of 3", Num.Thin("2 of 3"));
        Assert.Equal("12 3456", Num.Thin("12 3456"));   // not a group of three
    }

    // ── A2: code-like names ──

    [Theory]
    [InlineData("21HM0034US", true)]
    [InlineData("20XW0055GE", true)]
    [InlineData("2107113SG", true)]
    [InlineData("SM-S921B", true)]
    [InlineData("sdk_gphone64_arm64", true)]
    [InlineData("MS-7C91", true)]
    [InlineData("15-dw1001nia", true)]
    [InlineData("ThinkPad X1 Carbon Gen 11", false)]
    [InlineData("Surface Laptop 5", false)]
    [InlineData("XPS", false)]
    [InlineData("ROG Zephyrus G16", false)]
    [InlineData("PC (Ryzen 7 7800X3D)", false)]
    [InlineData("Vostro 3510", false)]
    [InlineData("", false)]
    public void Codes_are_recognised(string model, bool code) => Assert.Equal(code, DeviceTitle.LooksLikeCode(model));

    [Fact]
    public void A_code_shows_the_maker_and_puts_the_code_in_the_line()
    {
        Assert.Equal(new DeviceTitle.Shown("Lenovo", "21HM0034US"), DeviceTitle.Of(null, "LENOVO", "21HM0034US"));
        Assert.Equal(new DeviceTitle.Shown("Lenovo", "21HM0034US"), DeviceTitle.Of(null, "Lenovo", "21HM0034US"));
        Assert.Equal(new DeviceTitle.Shown("MSI", "MS-7C91"), DeviceTitle.Of(null, "MSI", "MS-7C91"));
        Assert.Equal(new DeviceTitle.Shown("HP", "15-dw1001nia"), DeviceTitle.Of(null, "HP", "15-dw1001nia"));
        // the maker already in front of the code
        Assert.Equal(new DeviceTitle.Shown("Samsung", "SM-S921B"), DeviceTitle.Of(null, "samsung", "samsung SM-S921B"));
    }

    [Fact]
    public void A_remembered_friendly_name_wins()
    {
        Assert.Equal(new DeviceTitle.Shown("Lenovo ThinkPad X1 Carbon Gen 11", null), DeviceTitle.Of("ThinkPad X1 Carbon Gen 11", "Lenovo", "21HM0034US"));
        Assert.Equal(new DeviceTitle.Shown("Lenovo ThinkPad X1 Carbon Gen 11", null), DeviceTitle.Of("Lenovo ThinkPad X1 Carbon Gen 11", "Lenovo", "21HM0034US"));
    }

    [Fact]
    public void A_remembered_name_that_is_still_the_code_counts_as_none()
    {
        Assert.Equal(new DeviceTitle.Shown("Lenovo", "21HM0034US"), DeviceTitle.Of("21HM0034US", "Lenovo", "21HM0034US"));
        Assert.Equal(new DeviceTitle.Shown("Lenovo", "21HM0034US"), DeviceTitle.Of("Lenovo 21HM0034US", "Lenovo", "21HM0034US"));
    }

    [Fact]
    public void Friendly_names_stay_as_they_are()
    {
        Assert.Equal(new DeviceTitle.Shown("ASUS ROG Zephyrus G16", null), DeviceTitle.Of(null, "ASUS", "ROG Zephyrus G16"));
        Assert.Equal(new DeviceTitle.Shown("Microsoft Surface Laptop 5", null), DeviceTitle.Of(null, "Microsoft", "Surface Laptop 5"));
        Assert.Equal(new DeviceTitle.Shown("PC (Ryzen 7 7800X3D)", null), DeviceTitle.Of(null, "", "PC (Ryzen 7 7800X3D)"));
        // no maker to show: the code itself
        Assert.Equal(new DeviceTitle.Shown("21HM0034US", null), DeviceTitle.Of(null, "", "21HM0034US"));
    }

    [Theory]
    [InlineData("LENOVO", "Lenovo")]
    [InlineData("acer", "Acer")]
    [InlineData("HP", "HP")]
    [InlineData("ASUS", "ASUS")]
    [InlineData("Micro-Star", "Micro-Star")]
    [InlineData("Dell", "Dell")]
    public void Makers_in_normal_case(string raw, string shown) => Assert.Equal(shown, DeviceTitle.Maker(raw));
}

/// <summary>Redesign polish B1/B2: the compare screens' words, the same as the phones'.</summary>
public class CompareWordsTests
{
    [Fact]
    public void The_faster_one_is_named_with_its_lead()
    {
        Assert.Equal("Lenovo Legion 7 is 12% faster overall", CompareWords.BenchmarkVerdict(11200, 10000, "Lenovo Legion 7", "HP Envy", false));
        Assert.Equal("HP Envy is 25% faster overall", CompareWords.BenchmarkVerdict(8000, 10000, "Lenovo Legion 7", "HP Envy", false));
    }

    [Theory]
    [InlineData(10300, 10000)]
    [InlineData(10000, 10340)]
    [InlineData(10000, 10000)]
    public void Within_three_percent_is_about_the_same(int a, int b) =>
        Assert.Equal("About the same overall", CompareWords.BenchmarkVerdict(a, b, "A", "B", false));

    [Fact]
    public void Four_percent_is_a_lead() => Assert.Equal("A is 4% faster overall", CompareWords.BenchmarkVerdict(10400, 10000, "A", "B", false));

    [Fact]
    public void The_same_model_says_this_run_and_that_run()
    {
        Assert.True(CompareWords.SameModel("Lenovo ThinkPad X1", "lenovo thinkpad x1 "));
        Assert.Equal("This run is 10% faster overall", CompareWords.BenchmarkVerdict(11000, 10000, "X", "X", true));
        Assert.Equal("That run is 10% faster overall", CompareWords.BenchmarkVerdict(10000, 11000, "X", "X", true));
        Assert.Equal("This run keeps 92% of its speed, that run keeps 81%", CompareWords.StressHeadline("X", 91.6, "X", 80.5, true));
    }

    [Fact]
    public void Section_leads_in_whole_percent()
    {
        Assert.Equal(new CompareWords.SectionLead(true, false, 20), CompareWords.Lead(6000, 5000));
        Assert.Equal(new CompareWords.SectionLead(false, false, 50), CompareWords.Lead(4000, 6000));
        Assert.Equal("+50%", CompareWords.LeadText(CompareWords.Lead(4000, 6000)!.Value));
        Assert.Equal("Even", CompareWords.LeadText(CompareWords.Lead(5000, 5000)!.Value));
        Assert.Equal("Even", CompareWords.LeadText(CompareWords.Lead(10001, 10000)!.Value));
        Assert.Null(CompareWords.Lead(null, 5000));
        Assert.Null(CompareWords.Lead(5000, 0));
    }

    [Fact]
    public void Stress_words_use_only_percentages()
    {
        Assert.Equal("Lenovo Legion 7 keeps 92% of its speed, iPhone 15 keeps 95%",
            CompareWords.StressHeadline("Lenovo Legion 7", 91.7, "iPhone 15", 94.6, false));
        Assert.Equal("Keeps 94% of its speed over 5 minutes", CompareWords.KeepsLine(94.2, 5));
        Assert.Equal("Keeps 100% of its speed over 1 minute", CompareWords.KeepsLine(99.5, 1));
    }
}
