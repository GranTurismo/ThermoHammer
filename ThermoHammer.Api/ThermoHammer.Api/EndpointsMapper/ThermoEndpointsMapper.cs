using System.Buffers.Text;
using System.Text;
using Microsoft.EntityFrameworkCore;
using ThermoHammer.Api.Models;
using ThermoHammer.Api.Tools;

namespace ThermoHammer.Api.EndpointsMapper;

public static class ThermoEndpointsMapper
{
    public static void MapEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGet("/health", () => "OK");

        app.MapPost("/session", async (ThermoDbContext db, ThermoEncryptor encryptor) =>
        {
            string encryptionKey = encryptor.GenerateKey();
            ThermoSession ts = new()
            {
                EncryptionKey = encryptionKey,
            };

            await db.Sessions.AddAsync(ts);
            await db.SaveChangesAsync();

            return Results.Ok(ts);
        });

        app.MapPost("/hammer", async (HammerRequest hammerRequest, ThermoDbContext db, ThermoEncryptor encryptor, DeviceModelResolver modelResolver, HttpResponse response) =>
        {
            var session = await db.Sessions.FirstOrDefaultAsync(s => s.Id == hammerRequest.SessionId);
            if (session is null)
                return Results.NotFound("Session not found");

            bool isValid = encryptor.IsValid(session.EncryptionKey, hammerRequest);

            if (!isValid)
                return Results.BadRequest("Invalid data");
            if (!HammerExtensions.IsVerified(hammerRequest.ValidityFlags))
                return Results.BadRequest("Only verified runs are accepted");

            session.State = SessionState.Closed;

            hammerRequest.DeviceModel = await modelResolver.ResolveModelAsync(hammerRequest.Os, hammerRequest.DeviceModel, hammerRequest.DeviceManufacturer);

            var hammer = hammerRequest.ToDao();
            await db.Hammers.AddAsync(hammer);
            await db.SaveChangesAsync();

            // The new run's id, for the app's share link (SITE/stress/{id}/). A header, so the body stays what
            // older apps already accept.
            response.Headers["X-Run-Id"] = hammer.Id.ToString(System.Globalization.CultureInfo.InvariantCulture);
            return Results.Ok("Data saved successfully");
        });

        app.MapGet("/leaderboard", async (ThermoDbContext db) =>
        {
            var hammers = await db.Hammers
            .Include(o => o.Session)
            .Where(o => o.ValidityFlags == null || (o.ValidityFlags & ~HammerExtensions.FreqMissing) == 0)
            .OrderByDescending(o => o.StabilityPercentage)
            .Select(o => o.ToDto())
            .ToListAsync();

            return Results.Ok(hammers);
        });

        app.MapGet("/stamps/{id:int}", async (int id, ThermoDbContext db) =>
        {
            var hammer = await db.Hammers.Include(h => h.Stamps).FirstOrDefaultAsync(h => h.Id == id);
            if (hammer is null)
                return Results.NotFound("Hammer not found");
            return Results.Ok(hammer.Stamps);
        });

        // ── GPU benchmark ───────────────────────────────────────────────────

        app.MapPost("/benchmark", async (BenchmarkRequest request, ThermoDbContext db, ThermoEncryptor encryptor, DeviceModelResolver modelResolver, BoardRuns board) =>
        {
            // an older app signs its own version's field list, which never matches this version's hash: tell it to update
            // before the hash check, or it would only see "Invalid data"
            if (request.BenchmarkVersion < BenchmarkScoring.CurrentVersion)
                return Results.BadRequest(BenchmarkScoring.UpdateMessage);
            var session = await db.Sessions.FirstOrDefaultAsync(s => s.Id == request.SessionId);
            if (session is null)
                return Results.NotFound("Session not found");
            if (session.State == SessionState.Closed)
                return Results.BadRequest("Session already used");
            if (!encryptor.IsValidBenchmark(session.EncryptionKey, request))
                return Results.BadRequest("Invalid data");
            if (BenchmarkScoring.Problem(request) is { } problem)
                return Results.BadRequest(problem);

            request.DeviceModel = await modelResolver.ResolveModelAsync(request.Os, request.DeviceModel, request.DeviceManufacturer);
            var run = request.ToDao();
            // the same run sent again (a second tap on Submit) would count as a second run of the model: one run, one row
            var sameModel = await db.BenchmarkRuns.AsNoTracking()
                .Where(r => r.BenchmarkVersion == run.BenchmarkVersion && r.Os == run.Os && r.DeviceModel == run.DeviceModel)
                .ToListAsync();
            if (sameModel.Any(r => BenchmarkScoring.SameRun(r, run)))
                return Results.Conflict("This run is already on the leaderboard");

            // the challenge it answers: a verified run on today's board, or none
            if (request.ChallengeOf is > 0 and var challenged)
                run.ChallengeOf = await db.BenchmarkRuns.AsNoTracking()
                    .Where(r => r.Id == challenged && r.ValidityFlags == 0 && r.BenchmarkVersion == BenchmarkScoring.CurrentVersion)
                    .Select(r => (int?)r.Id).FirstOrDefaultAsync();

            session.State = SessionState.Closed;
            await db.BenchmarkRuns.AddAsync(run);
            await db.SaveChangesAsync();
            board.Invalidate();

            // rank among phones: devices whose best verified run beats this one, plus one
            int better = await db.BenchmarkRuns
                .Where(r => r.BenchmarkVersion == run.BenchmarkVersion && r.ValidityFlags == 0
                         && r.TotalScore > run.TotalScore && r.DeviceModel != run.DeviceModel)
                .Select(r => r.DeviceModel).Distinct().CountAsync();
            // what's worth telling about it, and the duel when it answered a challenge (apps from before 2.3 ignore both)
            var runs = await board.CurrentAsync(db);
            var highlights = Highlights.For(run, runs, DateTime.UtcNow);
            var duel = run.ChallengeOf is int c && runs.FirstOrDefault(r => r.Id == c) is { } theirs ? Duel.Of(run, theirs) : null;
            return Results.Ok(new { id = run.Id, score = run.TotalScore, rank = better + 1, highlights, duel });
        });

        // verified runs only (BenchmarkScoring.IsVerified): no charger, battery saver, warm start or busy phone
        app.MapGet("/benchmark/leaderboard", async (ThermoDbContext db) =>
        {
            var runs = await db.BenchmarkRuns
                .Where(r => r.BenchmarkVersion == BenchmarkScoring.CurrentVersion && r.ValidityFlags == 0)
                .ToListAsync();
            return Results.Ok(BenchmarkScoring.Leaderboard(runs).Take(500));
        });

        // one run opened from the leaderboard: every section's numbers as text (verified runs only, like the board)
        app.MapGet("/benchmark/{id:int}", async (int id, ThermoDbContext db, BoardRuns board) =>
        {
            var run = await db.BenchmarkRuns.AsNoTracking().FirstOrDefaultAsync(r => r.Id == id && r.ValidityFlags == 0);
            if (run is null) return Results.NotFound();
            var dto = BenchmarkDetail.From(run);
            if (run.BenchmarkVersion == BenchmarkScoring.CurrentVersion)
            {
                // today's highlights, the challenge it answered, and who took its own challenge
                var runs = await board.CurrentAsync(db);
                dto.Highlights = Highlights.For(run, runs, DateTime.UtcNow);
                if (run.ChallengeOf is int c && runs.FirstOrDefault(r => r.Id == c) is { } theirs)
                    dto.Challenge = Duel.Of(run, theirs);
                dto.Answers = runs.Where(r => r.ChallengeOf == run.Id).OrderByDescending(r => r.CreatedAt).ThenByDescending(r => r.Id)
                    .Take(Duel.MaxAnswers).Select(a => Duel.Answer(a, run)).ToList();
            }
            return Results.Ok(dto);
        });

        // the challenges set by these runs (the app's own run ids) that someone took, newest first
        app.MapGet("/challenge/answers", async (string? ids, ThermoDbContext db, BoardRuns board) =>
        {
            var wanted = (ids ?? "").Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
                .Select(t => int.TryParse(t, System.Globalization.NumberStyles.None, System.Globalization.CultureInfo.InvariantCulture, out var v) ? v : 0)
                .Where(v => v > 0).Distinct().Take(200).ToHashSet();
            if (wanted.Count == 0) return Results.Ok(new List<ChallengeAnswer>());
            var runs = await board.CurrentAsync(db);
            var byId = runs.ToDictionary(r => r.Id);
            var answers = runs.Where(r => r.ChallengeOf is int c && wanted.Contains(c) && byId.ContainsKey(c))
                .OrderByDescending(r => r.CreatedAt).ThenByDescending(r => r.Id).Take(Duel.MaxAnswers)
                .Select(a => Duel.Answer(a, byId[a.ChallengeOf!.Value])).ToList();
            return Results.Ok(answers);
        });

        // Phone Health: how a model does — its verified runs, matched by the name submissions are stored under
        app.MapGet("/benchmark/model", async (string model, OsPlatform os, string? manufacturer, ThermoDbContext db, DeviceModelResolver modelResolver) =>
        {
            if (string.IsNullOrWhiteSpace(model)) return Results.BadRequest("Missing model");
            string resolved = await modelResolver.ResolveModelAsync(os, model, manufacturer);
            var runs = await db.BenchmarkRuns
                .Where(r => r.BenchmarkVersion == BenchmarkScoring.CurrentVersion && r.ValidityFlags == 0
                         && r.DeviceModel == resolved)
                .ToListAsync();
            return Results.Ok(BenchmarkScoring.ModelStats(resolved, runs));
        });

        // Stores the best-known name again for every Android run, after the name table or the device-specs service improved.
        // Safe to repeat: a name that is already right resolves to itself.
        app.MapGet("modelfix", async (ThermoDbContext db, DeviceModelResolver modelResolver) =>
        {
            int stress = 0, benchmark = 0;

            foreach (var item in await db.Hammers.ToListAsync())
            {
                var fixedModel = await modelResolver.ResolveModelAsync(item.Os, item.DeviceModel, item.DeviceManufacturer);
                if (fixedModel == item.DeviceModel) continue;
                item.DeviceModel = fixedModel;
                stress++;
            }

            foreach (var run in await db.BenchmarkRuns.ToListAsync())
            {
                var fixedModel = await modelResolver.ResolveModelAsync(run.Os, run.DeviceModel, run.DeviceManufacturer);
                if (fixedModel == run.DeviceModel) continue;
                run.DeviceModel = fixedModel;
                benchmark++;
            }

            await db.SaveChangesAsync();
            return Results.Ok($"Models updated successfully ({stress} stress runs, {benchmark} benchmark runs)");
        });
    }
}