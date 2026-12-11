using System.Globalization;
using System.Net.Http.Json;
using System.Text;
using ThermoHammer.Engine.Ai;
using ThermoHammer.Engine.Ux;

namespace ThermoHammer.Engine;

// ─────────────────────────────────────────────────────────────────────────────
// BENCHMARK SUBMISSION — the same payload and signed canonical string as the
// phone apps (Android's BenchmarkPayload, iOS's BenchmarkUpload.swift); the
// server re-scores every run from these raw results.
// ─────────────────────────────────────────────────────────────────────────────

/// <summary>The record's part that reads this PC (the rest, with no Windows calls, is in BenchmarkRecord.cs).</summary>
public sealed partial record BenchmarkRecord
{
    /// <summary>The run as kept on this PC: its Windows version and build, the model it was made on, and what the PC is made of (with the highest
    /// clock Windows reported while the run lasted).</summary>
    public static BenchmarkRecord From(BenchmarkResult r) =>
        From(r, DeviceInfo.OsVersion, DeviceInfo.OsBuild, DeviceInfo.Model, DeviceInfo.ReadSpecs(Telemetry.Shared.ClockPeakMhz));
}

/// <summary>One machine's best benchmark run, as GET /benchmark/leaderboard returns it.</summary>
public sealed record BenchmarkDto(int Id, string DeviceManufacturer, string DeviceModel, string? SocModel, string? GpuName, int Os,
    string OsVersion, int Score, int UxScore, int CpuScore, int AiScore, int MemScore, int TotalScore, double Test3Fps,
    bool RayTracing, int Runs)
{
    /// <summary>The name the boards print: the maker only when the model doesn't already start with it.</summary>
    public string Name => DeviceInfo.DisplayName(DeviceManufacturer, DeviceModel);
}

/// <summary>GET /benchmark/{id}: one run's numbers section by section, already written as text by the server — a new measurement needs no app update.
/// Since the server of 2.3 also what's worth telling about it ([Highlights]), the challenge it answered ([Challenge]) and who took its own
/// ([Answers]); since the server of 2.3.4 what the device is made of ([Hardware]: ready-written rows, "12 cores (8 + 4) · 20 threads"); an older
/// server leaves them out.</summary>
public sealed record BenchmarkDetail(int Id, DateTime CreatedAt, int BenchmarkVersion, string DeviceManufacturer, string DeviceModel,
    string? SocModel, string? GpuName, int Os, string OsVersion, string? OsBuild, string? AppVersion, int TotalScore, List<BenchmarkDetail.Section> Sections,
    List<Highlight>? Highlights = null, ChallengeDuel? Challenge = null, List<ChallengeAnswer>? Answers = null, List<SpecRow>? Hardware = null)
{
    /// <summary>The run as a challenge card shows it: device, platform, total and the five section scores.</summary>
    public ChallengeOpponent AsOpponent()
    {
        int Score(string key) => Sections?.FirstOrDefault(s => string.Equals(s.Key, key, StringComparison.OrdinalIgnoreCase))?.Score ?? 0;
        return new ChallengeOpponent(DeviceModel, Os, TotalScore, new SectionScores(Score("cpu"), Score("mem"), Score("gpu"), Score("ux"), Score("ai")));
    }

    /// <summary>The run's date in UTC, "27 Oct 2026": the server's day, not this PC's time zone (Android shows the same date).</summary>
    public string Date => (CreatedAt.Kind == DateTimeKind.Local ? CreatedAt.ToUniversalTime() : CreatedAt).ToString("d MMM yyyy", CultureInfo.InvariantCulture);

    public sealed record Section(string Key, string Title, int Score, List<Group> Groups);
    public sealed record Group(string Title, int? Points, List<Row> Rows);
    /// <summary>[Number] is the measurement behind [Value], for comparing two runs (null for text, or a test that didn't run);
    /// [Better] is "higher" or "lower", null when the number is context rather than performance.</summary>
    public sealed record Row(string Label, string Value, double? Number = null, string? Better = null);
}

/// <summary>GET /benchmark/model: one model's verified runs of the current scoring version.</summary>
public sealed record ModelStats(string DeviceModel, int Runs, ModelStats.Spread? Total, Dictionary<string, int>? Sections,
    Dictionary<string, int>? Parts, List<ModelStats.OsVersionStat>? ByOsVersion)
{
    public sealed record Spread(int Median, int P25, int P75, int Best);
    public sealed record OsVersionStat(string OsVersion, int Runs, int MedianTotal);
}

public static class BenchmarkUpload
{
    /// <summary>The full version, as the phones send theirs ("2.0.4").</summary>
    public static string AppVersion =>
        typeof(BenchmarkUpload).Assembly.GetName().Version is { } v ? $"{v.Major}.{v.Minor}.{Math.Max(v.Build, 0)}" : "?";

    /// <summary>Submits the run. A challenge waiting on this PC goes with it (challengeOf) when the run finished after the challenge arrived;
    /// when the server answers with the duel, the challenge is done. A failed submit, or an older run, leaves it waiting.</summary>
    public static async Task<BenchmarkSubmitResponse> Submit(BenchmarkRecord r)
    {
        int? challengeOf = Challenges.ChallengeOf(ChallengeStore.Shared.Pending, r.Timestamp);
        var session = await Api.CreateSession();
        var a = r.Ai;
        var m = r.Media ?? new MediaRecord();
        // The server trims every name and cuts it at 64 characters before it stores it, so it is sent that way: what the
        // board lists is then what "mine" and the model lookup compare with. A blank GPU name is turned away as "Missing device".
        string gpu = DeviceInfo.Clip(r.GpuName) is { Length: > 0 } g ? g : DeviceInfo.GpuName;
        // A 1% low can't be better than the average, but a few long frames among thousands (a PC does thousands of frames a
        // second) can pull the average below it, and the server turns away a low more than 5% above the average.
        static double Low(double low, double fps) => Math.Min(low, fps);
        var p = new BenchmarkPayload
        {
            SessionId = session.Id, BenchmarkVersion = r.Version, Os = DeviceInfo.OsPlatform, DeviceManufacturer = DeviceInfo.Clip(DeviceInfo.Manufacturer), DeviceModel = DeviceInfo.Clip(DeviceInfo.Model),
            OsVersion = DeviceInfo.Clip(DeviceInfo.OsVersion), OsBuild = DeviceInfo.ClipOrNull(DeviceInfo.OsBuild),
            SocModel = DeviceInfo.ClipOrNull(DeviceInfo.ShortCpu(DeviceInfo.CpuName)), GpuName = gpu,
            Test1Fps = r.Test1Fps, Test1LowFps = Low(r.Test1LowFps, r.Test1Fps), Test2Fps = r.Test2Fps, Test2LowFps = Low(r.Test2LowFps, r.Test2Fps),
            Test3Fps = r.RayTracing ? r.Test3Fps : 0, Test3LowFps = r.RayTracing ? Low(r.Test3LowFps, r.Test3Fps) : 0, RayTracing = r.RayTracing,
            WebLayout = r.WebLayout, WebCanvas = r.WebCanvas, WebCss = r.WebCss, WebSvg = r.WebSvg, WebJs = r.WebJs,
            QrRate = r.QrRate, MlkitQrRate = r.ReferenceQrRate,
            CpuMath = r.CpuMath, CpuData = r.CpuData, CpuCrypto = r.CpuCrypto, CpuMulti = r.CpuMulti,
            ScrollSpeed = r.ScrollSpeed, ScrollDropped = r.ScrollDropped,
            GalleryJpeg = r.GalleryJpeg, GalleryWebp = r.GalleryWebp, GalleryAvif = r.GalleryAvif, PhotoEdit = r.PhotoEdit,
            VideoAvc = r.VideoAvc, VideoHevc = r.VideoHevc, VideoVp9 = r.VideoVp9, VideoAv1 = r.VideoAv1,
            Video8kHevc = m.Video8kHevc, Video8kAv1 = m.Video8kAv1, VideoHardware = r.VideoHardware,
            ExportAvc = m.ExportAvc, ExportHevc = m.ExportHevc, ExportAv1 = m.ExportAv1, Export8kHevc = m.Export8kHevc,
            ExportAvcPsnr = m.ExportAvcPsnr, ExportHevcPsnr = m.ExportHevcPsnr, ExportAv1Psnr = m.ExportAv1Psnr,
            Export8kHevcPsnr = m.Export8kHevcPsnr, ExportHardware = m.ExportHardware,
            AiClassifyCpu = a[0], AiClassifyGpu = a[1], AiClassifyNpu = a[2], AiDetectCpu = a[3], AiDetectGpu = a[4], AiDetectNpu = a[5],
            AiSegmentCpu = a[6], AiSegmentGpu = a[7], AiSegmentNpu = a[8], AiUpscaleCpu = a[9], AiUpscaleGpu = a[10], AiUpscaleNpu = a[11],
            AiDepthCpu = a[12], AiDepthGpu = a[13], AiDepthNpu = a[14], AiSoundCpu = a[15], AiSoundGpu = a[16], AiSoundNpu = a[17],
            AiNpuRuntime = DeviceInfo.ClipOrNull(r.AiNpuRuntime),
            MemRead = r.MemRead, MemWrite = r.MemWrite, MemCopy = r.MemCopy, MemLatency = r.MemLatency,
            StorageSeqRead = r.StorageSeqRead, StorageSeqWrite = r.StorageSeqWrite,
            StorageRandomRead = r.StorageRandomRead, StorageRandomWrite = r.StorageRandomWrite, StorageDirect = r.StorageDirect,
            DbInsert = r.DbInsert, DbUpdate = r.DbUpdate, DbQuery = r.DbQuery,
            // no LLM test in version 5: its fields stay 0 and empty (they are still part of the signed text)
            LlmPrefillCpu = 0, LlmDecodeCpu = 0, LlmPrefillGpu = 0, LlmDecodeGpu = 0, LlmGpu = null, LlmFreeGb = 0,
            LlmPrefillNpu = 0, LlmDecodeNpu = 0, LlmNpu = null,
            ValidityFlags = r.ValidityFlags,
            AppVersion = DeviceInfo.ClipOrNull(AppVersion),
            ChallengeOf = challengeOf,
            Specs = r.Specs?.Clean(),   // as it was when the run was made
        };
        p.Hash = ThermoHasher.Hmac(session.EncryptionKey, p.Canonical());
        try
        {
            using var resp = await Api.Http.PostAsJsonAsync("benchmark", p, Api.Json);
            if (!resp.IsSuccessStatusCode)
                throw new BenchException($"Server rejected the run {await resp.Content.ReadAsStringAsync()}");
            var res = (await resp.Content.ReadFromJsonAsync<BenchmarkSubmitResponse>(Api.Json))!;
            AppTelemetry.LogResultUploaded("benchmark", true);
            if (challengeOf is { } answered && res.Duel is { } duel) ChallengeStore.Shared.Answered(answered, duel);
            return res;
        }
        catch
        {
            AppTelemetry.LogResultUploaded("benchmark", false);
            throw;
        }
    }

    public static async Task<List<BenchmarkDto>> FetchLeaderboard()
    {
        using var r = await Api.Http.GetAsync("benchmark/leaderboard");
        if (!r.IsSuccessStatusCode) throw new BenchException($"Leaderboard unavailable (HTTP {(int)r.StatusCode})");
        return (await r.Content.ReadFromJsonAsync<List<BenchmarkDto>>(Api.Json)) ?? [];
    }

    /// <summary>Null when the run is no longer on the board (the server answers 404).</summary>
    public static async Task<BenchmarkDetail?> FetchDetail(int id)
    {
        using var r = await Api.Http.GetAsync($"benchmark/{id}");
        if (r.StatusCode == System.Net.HttpStatusCode.NotFound) return null;
        if (!r.IsSuccessStatusCode) throw new BenchException($"Run unavailable (HTTP {(int)r.StatusCode})");
        return await r.Content.ReadFromJsonAsync<BenchmarkDetail>(Api.Json);
    }

    /// <summary>GET /challenge/answers: who took the challenges set by these runs (this PC's own), newest first; empty for none.</summary>
    public static async Task<List<ChallengeAnswer>> FetchChallengeAnswers(IReadOnlyCollection<int> ids)
    {
        if (ids.Count == 0) return [];
        using var r = await Api.Http.GetAsync("challenge/answers?ids=" + string.Join(",", ids.Select(i => i.ToString(CultureInfo.InvariantCulture))));
        if (!r.IsSuccessStatusCode) throw new BenchException($"Challenge answers unavailable (HTTP {(int)r.StatusCode})");
        return (await r.Content.ReadFromJsonAsync<List<ChallengeAnswer>>(Api.Json)) ?? [];
    }

    public static async Task<ModelStats?> FetchModelStats(string model)
    {
        using var r = await Api.Http.GetAsync($"benchmark/model?model={Uri.EscapeDataString(model)}&os={DeviceInfo.OsPlatform}");
        if (!r.IsSuccessStatusCode) return null;
        return await r.Content.ReadFromJsonAsync<ModelStats>(Api.Json);
    }
}

/// <summary>The PC's benchmark runs — the latest 100, which MY RUNS lists.</summary>
public sealed class BenchmarkHistoryStore
{
    public static readonly BenchmarkHistoryStore Shared = new();
    private const string File = "benchmark_history.json";
    public List<BenchmarkRecord> Records { get; private set; } = AppData.Load<List<BenchmarkRecord>>(File) ?? [];

    public void Add(BenchmarkRecord r) { Records = Records.Append(r).TakeLast(MyRuns.Kept).ToList(); AppData.Save(File, Records); }

    private const string DismissedKey = "benchmarkUpdate.dismissed";
    private readonly HashSet<string> dismissed = [.. Settings.Strings(DismissedKey)];

    /// <summary>The benchmark's "did the update change my PC?" for this PC now, unless it was dismissed (BenchmarkUpdateImpact).</summary>
    public BenchmarkUpdateImpact.Insight? UpdateInsight(string model, string? osVersion, string? osBuild) =>
        BenchmarkUpdateImpact.For(Records, model, osVersion, osBuild) is { } i && !dismissed.Contains(i.DismissKey) ? i : null;

    public void Dismiss(BenchmarkUpdateImpact.Insight i)
    {
        dismissed.Add(i.DismissKey);
        Settings.Set(DismissedKey, dismissed.TakeLast(50).ToList());
    }

    /// <summary>The run reached the leaderboard; [serverId] is its id there (its page and certificate), when the server said it.</summary>
    public void MarkSubmitted(Guid id, int? serverId)
    {
        foreach (var r in Records.Where(r => r.Id == id))
        {
            r.Submitted = true;
            if (serverId is > 0) r.ServerId = serverId;
        }
        AppData.Save(File, Records);
    }
}

/// <summary>Plain-text report of a benchmark run — every raw number, for sharing or pasting into a bug report (the phones' format).</summary>
public static class BenchmarkReport
{
    public static string Text(BenchmarkResult r, string time)
    {
        var s = new StringBuilder();
        void Line(string t) => s.Append(t).Append('\n');
        static string F(double v, int d = 2) => v.ToString("F" + d, CultureInfo.InvariantCulture);
        static string Pts(int v) => Num.Group(v);
        Line($"ThermoHammer benchmark report · app {BenchmarkUpload.AppVersion} (Windows {DeviceInfo.Architecture}) · {time}");
        Line($"{DeviceInfo.FullName} · {DeviceInfo.OsLabel(DeviceInfo.OsPlatform, DeviceInfo.OsVersion)} ({DeviceInfo.OsBuild}) · CPU {DeviceInfo.CpuName} · GPU {(r.GpuName.Length == 0 ? "?" : r.GpuName)} · {(DeviceInfo.TotalRamGb > 0 ? $"{DeviceInfo.TotalRamGb} GB" : "?")} RAM");
        Line($"TOTAL {Pts(r.Total)} = CPU {Pts(r.CpuScore)} + MEM {Pts(r.MemScore)} + GPU {Pts(r.GpuScore)} + UX {Pts(r.UxScore)} + AI {Pts(r.AiScore)} · validity flags {r.ValidityFlags}");
        Line($"Start · CPU share {Math.Round(r.StartCpuShare * 100)}% · waited {r.QuietWaitSec} s for background work · crypto {BenchCore.CryptoPath}");
        if (r.Cpu is { } cpu)
            foreach (var t in CpuTests.All)
            {
                var run = cpu.Runs.FirstOrDefault(x => x.Test == t);
                Line($"CPU {t.Number()} {t.Title()} · {Pts(cpu.Points(t))} pts · {F(cpu.Value(t))} · " +
                     (run == null ? "not run" : string.Join(", ", run.Rates.Select(x => $"{x.name} {F(x.rate, 1)}"))));
            }
        if (r.Mem is { } m)
        {
            Line($"MEM 1 RAM · {Pts(m.RamPoints)} pts · read {F(m.Ram.Read)}, write {F(m.Ram.Write)}, copy {F(m.Ram.Copy)} GB/s · latency {F(m.Ram.LatencyNs)} ns");
            Line($"MEM 2 STORAGE · {Pts(m.StoragePoints)} pts · seq read {F(m.Storage.SeqRead, 0)}, seq write {F(m.Storage.SeqWrite, 0)} MB/s · " +
                 $"random read {F(m.Storage.RandomRead, 0)}, random write {F(m.Storage.RandomWrite, 0)} IOPS · {m.Storage.FileMb} MB file, {(m.Storage.Direct ? "direct I/O" : "cached I/O")}");
            Line($"MEM 3 DATABASE · {Pts(m.DbPoints)} pts · insert {F(m.Db.Insert, 0)}, update {F(m.Db.Update, 0)} tx/s · query {F(m.Db.Query, 0)}/s");
        }
        foreach (var t in GpuTests.All)
        {
            var g = r.Gpu.FirstOrDefault(x => x.Test == t);
            if (g == null) { Line($"GPU {t.Number()} {t.Title()} · not run"); continue; }
            if (!g.Supported) { Line($"GPU {t.Number()} {t.Title()} · 0 pts · not run: {r.RayTracingProblem ?? "unsupported"}"); continue; }
            Line($"GPU {t.Number()} {t.Title()} · {Pts(g.Points)} pts · avg {F(g.AvgFps)} fps · 1% low {F(g.LowFps)} · stability {F(g.StabilityPct, 0)}% · {g.Frames} frames");
        }
        if (r.Ux is { } ux)
        {
            Line($"UX 1 WEB BROWSING · {Pts(ux.WebPoints)} pts · " + (ux.Web is { } w ? $"layout {F(w.Layout, 0)}, canvas {F(w.Canvas, 0)}, css {F(w.Css, 0)}, svg {F(w.Svg, 0)}, js {F(w.Js, 1)}" : "did not finish"));
            Line($"UX 2 WEB SCROLLING · {Pts(ux.ScrollPoints)} pts · " + (ux.Scroll is { } sc ? $"held {F(sc.Speed, 0)} px/s, {F(sc.DroppedPct, 1)}% frames dropped" : "did not finish"));
            Line($"UX 3 PHOTO GALLERY · {Pts(ux.GalleryPoints)} pts · " + (ux.Gallery is { } ga ? $"JPEG {F(ga.Jpeg)}, WebP {F(ga.Webp)}, AVIF {F(ga.Avif)} MP/s" : "did not finish"));
            Line($"UX 4 PHOTO EDITING · {Pts(ux.PhotoPoints)} pts · {F(ux.PhotoMps)} MP/s");
            Line($"UX 5 VIDEO PLAYBACK · {Pts(ux.VideoPoints)} pts · " + (ux.Video is { } v ? string.Join(", ", v.Codecs.Select(c =>
                c.Fps > 0 ? $"{c.Clip.Label()} {F(c.Fps)} fps ({(c.Hardware ? "HW" : "SW")} {c.Decoder ?? "?"})" : $"{c.Clip.Label()} 0 ({c.Error ?? "unsupported"})")) : "did not run"));
            if (ux.Video is { } vg)
                foreach (var c in Enum.GetValues<Ux.VideoCodec>())
                    Line("  plays " + c.Short().PadRight(5) + " " + string.Join(" ", Ux.VideoGrid.Tiers.Zip(Ux.VideoGrid.Playback(vg, c), (t, cell) => t.Label + cell.Mark())));
            Line($"UX 6 VIDEO EXPORT · {Pts(ux.ExportPoints)} pts · " + (ux.Export is { } e ? string.Join(", ", e.Jobs.Select(j =>
                j.Fps > 0 ? $"{j.Job.Label()} {j.Job.Res()} {F(j.Fps)} fps {F(j.Psnr, 1)} dB{(j.Psnr < UxScore.MinPsnr ? " LOW QUALITY" : "")} ({(j.Hardware ? "HW" : "SW")} {j.Encoder ?? "?"})"
                    : $"{j.Job.Label()} {j.Job.Res()} 0 ({j.Error ?? "unsupported"})")) : "did not run"));
            if (ux.Export is { } eg)
                foreach (var c in new[] { Ux.VideoCodec.Avc, Ux.VideoCodec.Hevc, Ux.VideoCodec.Av1 })
                    Line("  exports " + c.Short().PadRight(5) + " " + string.Join(" ", Ux.VideoGrid.Tiers.Zip(Ux.VideoGrid.Export(eg, c), (t, cell) => t.Label + cell.Mark())));
            Line($"UX 7 QR SCANNING · {Pts(ux.QrPoints)} pts · " + (ux.Qr is { } q
                ? $"ZXing {F(q.Rate)}/s ({q.Missed} missed), {q.ReferenceName} " + (q.ReferenceRate is { } rr ? $"{F(rr)}/s" : "n/a" + (q.ReferenceError is { } re ? $" ({re})" : "")) : "did not run"));
            if (ux.Error is { } ue) Line($"UX error: {ue}");
        }
        if (r.Ai is { } ai)
        {
            Line($"AI · {Pts(ai.Score)} pts = CPU {Pts(ai.AccelScore(AiAccel.Cpu))} · GPU {Pts(ai.AccelScore(AiAccel.Gpu))} (each half)");
            foreach (var t in AiTests.All)
            {
                var parts = AiTests.Scored.Select(a =>
                {
                    var run = ai.Runs.FirstOrDefault(x => x.Test == t && x.Accel == a);
                    double ips = run?.Ips ?? 0;
                    // a GPU's or an NPU's rate comes with how well its answer agreed with the CPU's (1.00 is a match)
                    string agreed = run?.Agreement is { } g ? string.Create(System.Globalization.CultureInfo.InvariantCulture, $" (agreement {g:0.00})") : "";
                    return ips > 0 ? $"{a.Label()} {F(ips)}/s{agreed}" : $"{a.Label()} 0 ({run?.Error ?? "not run"})";
                });
                Line($"AI {t.Number()} {t.Title()} · " + string.Join(", ", parts));
            }
        }
        foreach (var why in r.NotYet) Line($"Not run: {why}");
        return s.ToString();
    }
}
