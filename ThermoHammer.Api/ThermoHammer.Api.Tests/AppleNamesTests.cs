using ThermoHammer.Api.Models;
using ThermoHammer.Api.Tools;
using Xunit;

namespace ThermoHammer.Api.Tests;

/// <summary>An iPhone or iPad sent under its hardware code gets the name on the box. No database, no network.</summary>
public class AppleNamesTests
{
    [Theory]
    [InlineData("iPhone (iPhone19,4)", "iPhone Duo")]            // run 2098 on the live board
    [InlineData("iPhone19,4", "iPhone Duo")]
    [InlineData("iPhone (iPhone17,5)", "iPhone 16e")]
    [InlineData("iPhone (iPhone19,2)", "iPhone 18 Pro")]
    [InlineData("iPhone (iPhone19,3)", "iPhone 18 Pro Max")]
    [InlineData("iPhone (iPhone19,7)", "iPhone 18 Pro Max")]     // the same model under another regional code
    [InlineData("iPhone (iPhone18,6)", null)]                    // a code the table doesn't know stays as it came
    [InlineData("iPad (iPad16,10)", "iPad Air 13-inch (M4)")]
    [InlineData("iPad (iPad16,11)", "iPad Air 13-inch (M4)")]    // cellular variant, same name
    [InlineData("iPad (iPad15,7)", "iPad (A16)")]
    [InlineData("iPad (iPad13,6)", "iPad Pro 11-inch (3rd generation)")]
    [InlineData("iPad (iPad17,3)", "iPad Pro 13-inch (M5)")]
    public void A_hardware_code_becomes_the_name_on_the_box(string sent, string? expected)
    {
        Assert.Equal(expected is not null, AppleNames.TryResolve(sent, out string name));
        if (expected is not null) Assert.Equal(expected, name);
    }

    [Theory]
    [InlineData("iPhone 17 Pro")]
    [InlineData("iPhone SE (3rd Gen)")]
    [InlineData("iPad Air 13-inch (M4)")]
    [InlineData("iOS Device")]
    [InlineData("")]
    [InlineData(null)]
    public void A_name_that_is_already_a_name_is_left_alone(string? sent)
    {
        Assert.False(AppleNames.TryResolve(sent, out _));
    }

    [Fact]
    public async Task The_resolver_renames_iOS_runs_and_leaves_other_systems_alone()
    {
        var resolver = new DeviceModelResolver(new HttpClient());
        Assert.Equal("iPhone Duo", await resolver.ResolveModelAsync(OsPlatform.iOS, "iPhone (iPhone19,4)"));
        Assert.Equal("iPhone Duo", await resolver.ResolveModelAsync(OsPlatform.iOS, "iPhone Duo"));   // resolving twice changes nothing
        Assert.Equal("iPhone (iPhone19,1)", await resolver.ResolveModelAsync(OsPlatform.iOS, "iPhone (iPhone19,1)"));
        Assert.Equal("iPhone (iPhone19,4)", await resolver.ResolveModelAsync(OsPlatform.Windows, "iPhone (iPhone19,4)"));
    }

    [Fact]
    public void Every_name_is_listed_once_per_code()
    {
        // a duplicated code would make the table throw when it loads: this proves it loaded
        Assert.True(AppleNames.TryResolve("iPad (iPad19,2)", out string name));
        Assert.Equal("iPad mini (A20 Pro)", name);
    }
}
