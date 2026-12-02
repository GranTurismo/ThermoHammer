namespace ThermoHammer.Engine;

/// <summary>
/// CHALLENGES on this PC: the challenge waiting for the next benchmark (settings.json "challenge.pending": the run id, when it arrived,
/// and the challenger's run once it's been looked up) and the answers to this PC's own challenges (fetched, never kept; only which
/// were acknowledged is). The rules are in <see cref="Challenges"/>; the phones keep the same state.
/// </summary>
public sealed class ChallengeStore
{
    public static readonly ChallengeStore Shared = new();
    private const string PendingKey = "challenge.pending", SeenKey = "challenge.answersSeen";

    private PendingChallenge? pending = Settings.Get<PendingChallenge>(PendingKey);
    private readonly List<int> seenOrder = Settings.Get<List<int>>(SeenKey) ?? [];
    private readonly HashSet<int> seen;
    private List<ChallengeAnswer> answers = [];
    private DateTime? lastPoll;
    private bool fetching, polling;

    private ChallengeStore() => seen = [.. seenOrder];

    /// <summary>Raised on the UI thread when the waiting challenge or the unacknowledged answers change.</summary>
    public event Action? Changed;

    /// <summary>The challenge waiting for this PC's next benchmark; one that has waited 14 days is dropped.</summary>
    public PendingChallenge? Pending
    {
        get
        {
            if (pending is { } p && p.Expired(DateTime.UtcNow)) Save(null);
            return pending;
        }
    }

    /// <summary>Answers to this PC's challenges not acknowledged yet, newest first.</summary>
    public IReadOnlyList<ChallengeAnswer> Unseen => Challenges.Unseen(answers, seen);

    /// <summary>
    /// A challenge arrived — <paramref name="source"/> "link" (a thermohammer:// link) or "board" (TAKE THE CHALLENGE). It replaces any
    /// waiting one. <paramref name="opponent"/>: the challenger's run when it's known already (the board); otherwise it's looked up now,
    /// or once the PC is online.
    /// </summary>
    public void Receive(int runId, string source, ChallengeOpponent? opponent = null)
    {
        AppTelemetry.LogChallengeOpened(source);
        Save(new PendingChallenge(runId, DateTime.UtcNow, opponent));
        _ = FetchOpponent();
    }

    /// <summary>NOT NOW: the challenge is dropped.</summary>
    public void Dismiss() => Save(null);

    /// <summary>A submit that answered challenge [runId] came back with the duel: that challenge is done (one that arrived meanwhile stays).</summary>
    public void Answered(int runId, ChallengeDuel duel)
    {
        AppTelemetry.LogChallengeAnswered(duel.Won, duel.Margin);
        if (pending?.RunId == runId) Save(null);
    }

    /// <summary>Looks up the waiting challenge's run when it isn't known yet. A run the server doesn't know (404) drops the challenge
    /// without a word; offline, or the server unreachable, it stays for the next try (the home screen asks again).</summary>
    public async Task FetchOpponent()
    {
        if (fetching || Pending is not { Opponent: null } p || !NetworkMonitor.Shared.IsConnected) return;
        fetching = true;
        try
        {
            var d = await BenchmarkUpload.FetchDetail(p.RunId);
            // replaced or dismissed while it loaded: the newer state wins
            if (pending is { Opponent: null } now && now.RunId == p.RunId) Save(d == null ? null : now with { Opponent = d.AsOpponent() });
        }
        catch (Exception) { /* no connection or no server: the id stays and is looked up later */ }
        finally { fetching = false; }
        // a newer challenge that arrived while this one loaded
        if (pending is { Opponent: null } next && next.RunId != p.RunId) _ = FetchOpponent();
    }

    /// <summary>Asks the server who took this PC's challenges (its own run ids): the first time whenever it's online, then at most every
    /// 10 minutes. Failures are silent.</summary>
    public async Task PollAnswers()
    {
        var now = DateTime.UtcNow;
        if (polling || !NetworkMonitor.Shared.IsConnected || !Challenges.ShouldPoll(lastPoll, now)) return;
        var ids = Challenges.OwnIds(BenchmarkHistoryStore.Shared.Records);
        if (ids.Count == 0) return;
        polling = true;
        lastPoll = now;
        try
        {
            answers = await BenchmarkUpload.FetchChallengeAnswers(ids);
            Raise();
        }
        catch (Exception) { }
        finally { polling = false; }
    }

    /// <summary>OK on CHALLENGE ANSWERED: that answer is done and the next one (if any) shows.</summary>
    public void MarkSeen(ChallengeAnswer a)
    {
        if (!seen.Add(a.Answer.Id)) return;
        seenOrder.Add(a.Answer.Id);
        if (seenOrder.Count > Challenges.MaxSeen) seenOrder.RemoveRange(0, seenOrder.Count - Challenges.MaxSeen);
        Settings.Set(SeenKey, seenOrder);
        AppTelemetry.LogChallengeAnswerSeen(a.ChallengerWon);
        Raise();
    }

    private void Save(PendingChallenge? p)
    {
        pending = p;
        Settings.Set(PendingKey, p);
        Raise();
    }

    private void Raise()
    {
        var d = System.Windows.Application.Current?.Dispatcher;
        if (d == null || d.CheckAccess()) Changed?.Invoke();
        else d.BeginInvoke(() => Changed?.Invoke());
    }
}
