using System.Diagnostics;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// HIGHLIGHTS AND CHALLENGES on screen — the server's highlights under a run, the
// home screen's CHALLENGE and CHALLENGE ANSWERED cards, and the duel on the result
// screen. The words are the server's or ShareLinks'/Challenges' (the phones' too).
// ─────────────────────────────────────────────────────────────────────────────

/// <summary>A run's highlights as the server words them: the first one prominent in the accent colour, the others smaller.</summary>
public static class HighlightLines
{
    /// <summary>Null when there are none (an older server, or nothing worth telling).</summary>
    public static FrameworkElement? View(IReadOnlyList<Highlight>? highlights, TextAlignment align = TextAlignment.Center)
    {
        var lines = highlights?.Where(h => !string.IsNullOrWhiteSpace(h.Text)).Take(3).ToList();
        if (lines is not { Count: > 0 }) return null;
        var col = Ui.VStack(3, Ui.Text(lines[0].Text, 15, Forge.PhaseMeasured, Forge.W.Black, wrap: true, align: align));
        foreach (var h in lines.Skip(1)) col.Children.Add(Ui.Text(h.Text, 9.5, Forge.Ink2, Forge.W.Bold, wrap: true, align: align));
        return col;
    }
}

/// <summary>
/// CHALLENGE on the home screen: someone's run to beat, from a challenge link or TAKE THE CHALLENGE on the board. TAKE THE CHALLENGE
/// starts the benchmark like the RUN BENCHMARK button; NOT NOW drops the challenge.
/// </summary>
public sealed class ChallengeCard : Grid
{
    public static Color Accent => BenchmarkCompareView.ColorB;

    public ChallengeCard(PendingChallenge challenge, Action onTake, Action onNotNow)
    {
        var accent = Accent;
        var head = Ui.HStack(8, new StatusLed(accent).Align(HorizontalAlignment.Left, VerticalAlignment.Center), Ui.Engraved("CHALLENGE", accent, 10),
            Ui.Spacer(), Ui.Button(Ui.Engraved("NOT NOW", size: 7.5), onNotNow, Colors.Transparent, 6, 6, 4));
        var col = Ui.VStack(10, head,
            Ui.Text(Challenges.CardText(challenge.Opponent), 11, Forge.Ink0, Forge.W.Bold, wrap: true),
            Ui.Button("TAKE THE CHALLENGE", onTake, accent.WithAlpha(0.12), accent, 10, Forge.W.Black, 10, 12, stroke: accent.WithAlpha(0.5)));
        Children.Add(Ui.Box(col, Forge.Surface, 12, 14, accent.WithAlpha(0.3)));
        Children.Add(new CornerTicks { Color = accent.WithAlpha(0.5) });
    }
}

/// <summary>
/// CHALLENGE ANSWERED on the home screen: the newest answer to one of this PC's challenges not acknowledged yet, in the server's
/// words; "+N more" when there are others. SEE THE DUEL opens the answering run's page; OK moves on to the next.
/// </summary>
public sealed class ChallengeAnswerCard : Grid
{
    public ChallengeAnswerCard(ChallengeAnswer answer, int unseen, Action onOk)
    {
        var accent = BenchmarkCompareView.ColorA;
        var head = Ui.HStack(8, new StatusLed(accent).Align(HorizontalAlignment.Left, VerticalAlignment.Center), Ui.Engraved("CHALLENGE ANSWERED", accent, 10),
            Ui.Spacer(), unseen > 1 ? Ui.Text(Challenges.MoreText(unseen), 9, Forge.Ink1, Forge.W.Bold).Align(HorizontalAlignment.Right, VerticalAlignment.Center) : null);
        var buttons = Ui.HStack(10,
            Ui.Button("SEE THE DUEL", () => Open(ShareLinks.Run(answer.Answer.Id)), accent.WithAlpha(0.12), accent, 10, Forge.W.Black, 10, 12,
                stroke: accent.WithAlpha(0.5)).Grow(),
            Ui.Button("OK", onOk, Forge.Interact, Forge.Ink0, 10, Forge.W.Black, 10, 12).Grow());
        var col = Ui.VStack(10, head, Ui.Text(answer.Text, 11, Forge.Ink0, Forge.W.Bold, wrap: true), buttons);
        Children.Add(Ui.Box(col, Forge.Surface, 12, 14, accent.WithAlpha(0.3)));
        Children.Add(new CornerTicks { Color = accent.WithAlpha(0.5) });
    }

    private static void Open(string url)
    {
        try { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); }
        catch (Exception) { /* no browser to open it with */ }
    }
}

/// <summary>
/// The duel on the result screen, right under the rank: the run just submitted against the challenge it answered — the server's
/// headline and detail, each section as two bars (this PC in the compare screen's A colour, the challenger in B, each scaled to
/// the larger of the two), and SEND IT BACK.
/// </summary>
public static class DuelBlock
{
    public static FrameworkElement View(ChallengeDuel duel, string myName, Action onSendBack)
    {
        Color mine = BenchmarkCompareView.ColorA, theirs = BenchmarkCompareView.ColorB;
        var headColor = duel.Won switch { true => mine, false => theirs, null => Forge.Ink0 };
        var col = Ui.VStack(8,
            Ui.Engraved("CHALLENGE", ChallengeCard.Accent, 10).Align(HorizontalAlignment.Center),
            Ui.Text(duel.Headline, 18, headColor, Forge.W.Black, wrap: true, align: TextAlignment.Center),
            Ui.Text(duel.Detail, 10, Forge.Ink1, wrap: true, align: TextAlignment.Center),
            Legend(myName, duel.Opponent.DeviceModel, mine, theirs).Pad(0, 4, 0, 0));
        foreach (var s in duel.Sections ?? []) col.Children.Add(Row(s, mine, theirs));
        col.Children.Add(Ui.Button("SEND IT BACK", onSendBack, theirs, Forge.Bg, 12, Forge.W.Black, 12, 14).Pad(0, 6, 0, 0));
        var box = Ui.Box(col, Forge.Surface, 14, 0, theirs.WithAlpha(0.45));
        box.Padding = new Thickness(14, 12, 14, 14);
        return box;
    }

    /// <summary>Which colour is which: this PC on the left, the challenger on the right.</summary>
    private static FrameworkElement Legend(string myName, string theirName, Color mine, Color theirs)
    {
        var row = Ui.HStack(8,
            Ui.HStack(6, Dot(mine), Ui.Text(myName, 9, mine, Forge.W.Bold).Grow()).Grow(),
            Ui.Text("VS", 8, Forge.Ink2, Forge.W.Black),
            Ui.HStack(6, Ui.Text(theirName, 9, theirs, Forge.W.Bold, align: TextAlignment.Right).Grow(), Dot(theirs)).Grow());
        row.Stretch = false;
        foreach (FrameworkElement c in row.Children) c.VerticalAlignment = VerticalAlignment.Center;
        return row;
    }

    private static Ellipse Dot(Color c) => new() { Width = 7, Height = 7, Fill = c.Brush(), VerticalAlignment = VerticalAlignment.Center };

    /// <summary>One section: my score, my bar (growing left from the middle), the section, their bar, their score — the compare screen's mirror.</summary>
    private static FrameworkElement Row(DuelSection s, Color mine, Color theirs)
    {
        var (a, b) = Challenges.BarShares(s.Mine, s.Theirs);
        bool aLit = s.Mine >= s.Theirs, bLit = s.Theirs >= s.Mine;
        var row = Ui.HStack(8,
            Ui.Text(s.Mine.N0(), 11, aLit ? mine : Forge.Ink1, Forge.W.Black, align: TextAlignment.Right).Size(w: 64),
            new CompareHalfBar(a, mine, aLit, towardLeft: true, height: 7).Grow(),
            Ui.Text(s.Title, 9, Forge.Ink1, Forge.W.Black, align: TextAlignment.Center).Size(w: 86),
            new CompareHalfBar(b, theirs, bLit, towardLeft: false, height: 7).Grow(),
            Ui.Text(s.Theirs.N0(), 11, bLit ? theirs : Forge.Ink1, Forge.W.Black).Size(w: 64));
        row.Stretch = false;
        foreach (FrameworkElement c in row.Children) c.VerticalAlignment = VerticalAlignment.Center;
        return row;
    }
}
