using System.Text.RegularExpressions;

namespace ThermoHammer.Api.Tools;

/// <summary>
/// The name an iPhone or iPad is shown under. The Apple apps send the marketing name when they know the hardware code
/// ("iPhone 17 Pro"), and the code itself behind the family when they don't: "iPhone (iPhone19,4)", "iPad (iPad16,10)". A phone
/// released after the app was built, and every iPad, arrived that way. This table turns such a code into the name on the box, on
/// the server, so every app version gets it without an update. Codes come from EveryMac's lists of model identifiers; a code that
/// isn't here stays as the app sent it.
/// </summary>
public static class AppleNames
{
    // one name for every identifier of a model (Wi-Fi, cellular, regional variants)
    private static readonly (string Name, string[] Codes)[] Models =
    {
        ("iPhone 16e", new[] { "iPhone17,5" }),
        ("iPhone 17 Pro", new[] { "iPhone18,1" }),
        ("iPhone 17 Pro Max", new[] { "iPhone18,2" }),
        ("iPhone 17", new[] { "iPhone18,3" }),
        ("iPhone Air", new[] { "iPhone18,4" }),
        ("iPhone 17e", new[] { "iPhone18,5" }),
        ("iPhone 18 Pro", new[] { "iPhone19,2" }),
        ("iPhone 18 Pro Max", new[] { "iPhone19,3", "iPhone19,7" }),
        ("iPhone Duo", new[] { "iPhone19,4" }),

        ("iPad Pro 11-inch (1st generation)", new[] { "iPad8,1", "iPad8,2", "iPad8,3", "iPad8,4" }),
        ("iPad Pro 12.9-inch (3rd generation)", new[] { "iPad8,5", "iPad8,6", "iPad8,7", "iPad8,8" }),
        ("iPad Pro 11-inch (2nd generation)", new[] { "iPad8,9", "iPad8,10" }),
        ("iPad Pro 12.9-inch (4th generation)", new[] { "iPad8,11", "iPad8,12" }),
        ("iPad mini (5th generation)", new[] { "iPad11,1", "iPad11,2" }),
        ("iPad Air (3rd generation)", new[] { "iPad11,3", "iPad11,4" }),
        ("iPad (8th generation)", new[] { "iPad11,6", "iPad11,7" }),
        ("iPad (9th generation)", new[] { "iPad12,1", "iPad12,2" }),
        ("iPad Air (4th generation)", new[] { "iPad13,1", "iPad13,2" }),
        ("iPad Pro 11-inch (3rd generation)", new[] { "iPad13,4", "iPad13,5", "iPad13,6", "iPad13,7" }),
        ("iPad Pro 12.9-inch (5th generation)", new[] { "iPad13,8", "iPad13,9", "iPad13,10", "iPad13,11" }),
        ("iPad Air (5th generation)", new[] { "iPad13,16", "iPad13,17" }),
        ("iPad (10th generation)", new[] { "iPad13,18", "iPad13,19" }),
        ("iPad mini (6th generation)", new[] { "iPad14,1", "iPad14,2" }),
        ("iPad Pro 11-inch (4th generation)", new[] { "iPad14,3", "iPad14,4" }),
        ("iPad Pro 12.9-inch (6th generation)", new[] { "iPad14,5", "iPad14,6" }),
        ("iPad Air 11-inch (M2)", new[] { "iPad14,8", "iPad14,9" }),
        ("iPad Air 13-inch (M2)", new[] { "iPad14,10", "iPad14,11" }),
        ("iPad Air 11-inch (M3)", new[] { "iPad15,3", "iPad15,4" }),
        ("iPad Air 13-inch (M3)", new[] { "iPad15,5", "iPad15,6" }),
        ("iPad (A16)", new[] { "iPad15,7", "iPad15,8" }),
        ("iPad mini (A17 Pro)", new[] { "iPad16,1", "iPad16,2" }),
        ("iPad Pro 11-inch (M4)", new[] { "iPad16,3", "iPad16,4" }),
        ("iPad Pro 13-inch (M4)", new[] { "iPad16,5", "iPad16,6" }),
        ("iPad Air 11-inch (M4)", new[] { "iPad16,8", "iPad16,9" }),
        ("iPad Air 13-inch (M4)", new[] { "iPad16,10", "iPad16,11" }),
        ("iPad Pro 11-inch (M5)", new[] { "iPad17,1", "iPad17,2" }),
        ("iPad Pro 13-inch (M5)", new[] { "iPad17,3", "iPad17,4" }),
        ("iPad mini (A20 Pro)", new[] { "iPad19,1", "iPad19,2" }),
    };

    private static readonly Dictionary<string, string> ByCode = Models
        .SelectMany(m => m.Codes.Select(c => (Code: c, m.Name)))
        .ToDictionary(x => x.Code, x => x.Name, StringComparer.Ordinal);

    // "iPhone (iPhone19,4)", "iPad (iPad16,10)", or the bare "iPhone19,4"
    private static readonly Regex CodeInName = new(@"^(?:(?:iPhone|iPad)\s*\(\s*)?((?:iPhone|iPad)\d+,\d+)\s*\)?$", RegexOptions.Compiled);

    /// <summary>The name on the box for a code the app sent in its place; false when the name is already one, or the code is new.</summary>
    public static bool TryResolve(string? deviceModel, out string name)
    {
        name = "";
        if (string.IsNullOrWhiteSpace(deviceModel)) return false;
        var match = CodeInName.Match(deviceModel.Trim());
        return match.Success && ByCode.TryGetValue(match.Groups[1].Value, out name!);
    }
}
