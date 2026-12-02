using Microsoft.EntityFrameworkCore;
using ThermoHammer.Api.Models;

namespace ThermoHammer.Api.Tools;

/// <summary>
/// The current board's verified runs, read at most every <see cref="Ttl"/>: highlights and challenges compare a run with
/// all of them, and run pages are opened far more often than runs arrive. A new run clears it.
/// </summary>
public sealed class BoardRuns
{
    public static readonly TimeSpan Ttl = TimeSpan.FromSeconds(30);

    private readonly SemaphoreSlim _gate = new(1, 1);
    private List<BenchmarkRun>? _runs;
    private DateTime _at;

    public async Task<List<BenchmarkRun>> CurrentAsync(ThermoDbContext db)
    {
        await _gate.WaitAsync();
        try
        {
            if (_runs is null || DateTime.UtcNow - _at > Ttl)
            {
                _runs = await db.BenchmarkRuns.AsNoTracking()
                    .Where(r => r.BenchmarkVersion == BenchmarkScoring.CurrentVersion && r.ValidityFlags == 0)
                    .ToListAsync();
                _at = DateTime.UtcNow;
            }
            return _runs;
        }
        finally
        {
            _gate.Release();
        }
    }

    public void Invalidate()
    {
        _gate.Wait();
        try { _runs = null; }
        finally { _gate.Release(); }
    }
}
