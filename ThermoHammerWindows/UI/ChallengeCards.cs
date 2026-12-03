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

/// <summary>A run's highlights as the server words them: the first one prominent in teal, the others smaller.</summary>
public static class HighlightLines
{
    /// <summary>Null when there are none (an older server, or nothing worth telling).</summary>
    public static FrameworkElement? View(IReadOnlyList<Highlight>? highlights, TextAlignment align = TextAlignment.Center)
    {
        var lines = highlights?.Where(h => !string.IsNullOrWhiteSpace(h.Text)).Take(3).ToList();
        if (lines is not { Count: > 0 }) return null;
        var first = D.Title(lines[0].Text, 17, D.Teal);
        first.TextAlignment = align;
        var col = Ui.VStack(4, first);
        foreach (var h in lines.Skip(1))
        {
            var t = D.Caption(h.Text, 13);
            t.TextAlignment = align;
            col.Children.Add(t);
        }
        return col;
    }
}

/// <summary>
/// The challenge card on Home: someone's run to beat, from a challenge link or Take the challenge on the rankings. Take the challenge
/// starts the benchmark like Run benchmark; Not now drops the challenge.
/// </summary>
public sealed class ChallengeCard : Grid
{
    public static Color Accent => BenchmarkCompareView.ColorB;

    public ChallengeCard(PendingChallenge challenge, Action onTake, Action onNotNow)
    {
        var accent = Accent;
        var col = Ui.VStack(12,
            D.Row(8, D.Dot(accent), D.Eyebrow("Challenge", accent)),
            D.Title(Challenges.CardText(challenge.Opponent), 16),
            D.Row(10, D.Small("Take the challenge", onTake, accent, filled: true), D.Link("Not now", onNotNow, D.Ink1)));
        Children.Add(D.Card(col, 20, accent.WithAlpha(0.45)));
    }
}

/// <summary>
/// Challenge answered, on Home: the newest answer to one of this PC's challenges not acknowledged yet, in the server's words; "+N more"
/// when there are others. See the duel opens the answering run's page; OK moves on to the next.
/// </summary>
public sealed class ChallengeAnswerCard : Grid
{
    public ChallengeAnswerCard(ChallengeAnswer answer, int unseen, Action onOk)
    {
        var accent = BenchmarkCompareView.ColorA;
        var head = Ui.HStack(8, D.Row(8, D.Dot(accent), D.Eyebrow("Challenge answered", accent)).Grow(),
            unseen > 1 ? D.Mono(Challenges.MoreText(unseen), 12, D.Ink1).Align(HorizontalAlignment.Right, VerticalAlignment.Center) : null);
        var col = Ui.VStack(12, head, D.Title(answer.Text, 16),
            D.Row(10, D.Small("See the duel", () => D.Open(ShareLinks.Run(answer.Answer.Id)), accent), D.Small("OK", onOk)));
        Children.Add(D.Card(col, 20, accent.WithAlpha(0.45)));
    }
}

/// <summary>
/// The duel on the result screen: the run just submitted against the challenge it answered — the server's headline and detail, each
/// section as two bars (this PC in the compare screen's A colour, the challenger in B, each scaled to the larger of the two), and Send
/// it back.
/// </summary>
public static class DuelBlock
{
    public static FrameworkElement View(ChallengeDuel duel, string myName, Action onSendBack)
    {
        Color mine = BenchmarkCompareView.ColorA, theirs = BenchmarkCompareView.ColorB;
        var headColor = duel.Won switch { true => mine, false => theirs, null => D.Ink0 };
        var col = Ui.VStack(10,
            D.Row(8, D.Dot(ChallengeCard.Accent), D.Eyebrow("Challenge", ChallengeCard.Accent)),
            D.Title(duel.Headline, 22, headColor),
            D.Caption(duel.Detail, 13),
            Legend(myName, duel.Opponent.DeviceModel, mine, theirs).Pad(0, 4, 0, 0));
        foreach (var s in duel.Sections ?? []) col.Children.Add(Row(s, mine, theirs));
        col.Children.Add(D.Small("Send it back", onSendBack, theirs, filled: true).Pad(0, 6, 0, 0));
        return D.Card(col, 20, theirs.WithAlpha(0.45));
    }

    /// <summary>Which colour is which: this PC on the left, the challenger on the right.</summary>
    private static FrameworkElement Legend(string myName, string theirName, Color mine, Color theirs)
    {
        var row = Ui.HStack(8,
            Ui.HStack(6, Dot(mine), Ui.Text(myName, 13, mine, Forge.W.Bold, display: true).Grow()).Grow(),
            D.Mono("vs", 11, D.Ink2),
            Ui.HStack(6, Ui.Text(theirName, 13, theirs, Forge.W.Bold, display: true, align: TextAlignment.Right).Grow(), Dot(theirs)).Grow());
        row.Stretch = false;
        foreach (FrameworkElement c in row.Children) c.VerticalAlignment = VerticalAlignment.Center;
        return row;
    }

    private static Ellipse Dot(Color c) => new() { Width = 7, Height = 7, Fill = c.Brush(), VerticalAlignment = VerticalAlignment.Center };

    /// <summary>One section as the compare screen draws it: its name, my score, a bar from the centre toward the leader with "+N%", their score.</summary>
    private static FrameworkElement Row(DuelSection s, Color mine, Color theirs)
    {
        var lead = CompareWords.Lead(s.Mine, s.Theirs);
        Color? leader = lead is { Even: false } l ? (l.ALeads ? mine : theirs) : null;
        var g = new Grid { MinHeight = 30 };
        foreach (var w in new[] { new GridLength(96), new GridLength(64), new GridLength(1, GridUnitType.Star), new GridLength(64) })
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(FrameworkElement e, int column) { e.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(e, column); g.Children.Add(e); }
        Put(Ui.Text(s.Title, 12, D.Ink1, Forge.W.Bold, display: true), 0);
        Put(D.Mono(s.Mine.N0(), 13, lead is { Even: false, ALeads: true } ? mine : D.Ink1, Forge.W.Bold, TextAlignment.Right), 1);
        Put(new CenterBar(lead, leader, 50) { Height = 24, Margin = new Thickness(10, 0, 10, 0) }, 2);
        Put(D.Mono(s.Theirs.N0(), 13, lead is { Even: false, ALeads: false } ? theirs : D.Ink1, Forge.W.Bold), 3);
        return g;
    }
}
