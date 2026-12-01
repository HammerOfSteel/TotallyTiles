using TotallyTiles.Engine.Content;
using TotallyTiles.Engine.Transitions;

namespace TotallyTiles.Engine.Scheduling;

public sealed class TileScheduler
{
    private readonly object sync = new();
    private readonly string[] tileIds;
    private readonly ImagePool pool;
    private readonly ITileSchedulerDelegate schedulerDelegate;
    private readonly ITileSchedulerTimerFactory timerFactory;
    private readonly Random random;
    private readonly Dictionary<string, ITileSchedulerTimer> activeTimers = new(StringComparer.Ordinal);
    private readonly Dictionary<string, string> currentPaths = new(StringComparer.Ordinal);
    private TimingSettings timing;
    private bool isStarted;
    private long generation;

    public TileScheduler(
        IEnumerable<string> tileIds,
        ImagePool pool,
        TimingSettings timing,
        ITileSchedulerDelegate schedulerDelegate,
        ITileSchedulerTimerFactory? timerFactory = null,
        Random? random = null)
    {
        ArgumentNullException.ThrowIfNull(tileIds);
        ArgumentNullException.ThrowIfNull(pool);
        ArgumentNullException.ThrowIfNull(timing);
        ArgumentNullException.ThrowIfNull(schedulerDelegate);

        this.tileIds = tileIds.ToArray();
        if (this.tileIds.Any(string.IsNullOrWhiteSpace) ||
            this.tileIds.Distinct(StringComparer.Ordinal).Count() != this.tileIds.Length)
        {
            throw new ArgumentException("Tile IDs must be non-empty and unique.", nameof(tileIds));
        }

        this.pool = pool;
        this.timing = timing;
        this.schedulerDelegate = schedulerDelegate;
        this.timerFactory = timerFactory ?? new ThreadingTileSchedulerTimerFactory();
        this.random = random ?? Random.Shared;
    }

    public void Start()
    {
        long currentGeneration;
        lock (sync)
        {
            if (isStarted)
            {
                return;
            }

            isStarted = true;
            currentGeneration = ++generation;
        }

        foreach (var tileId in tileIds)
        {
            ScheduleNextCycle(tileId, initial: true, currentGeneration);
        }
    }

    public void Stop()
    {
        lock (sync)
        {
            isStarted = false;
            generation++;
            foreach (var timer in activeTimers.Values)
            {
                timer.Dispose();
            }

            activeTimers.Clear();
        }
    }

    public void UpdateTiming(TimingSettings newTiming)
    {
        ArgumentNullException.ThrowIfNull(newTiming);
        lock (sync)
        {
            timing = newTiming;
        }
    }

    private void ScheduleNextCycle(string tileId, bool initial, long expectedGeneration)
    {
        lock (sync)
        {
            if (!IsCurrentGeneration(expectedGeneration))
            {
                return;
            }

            var interval = initial
                ? timing.InitialStaggerSeconds
                : timing.RandomizedSwapInterval(random);
            var timer = timerFactory.Create(() => FireCycle(tileId, expectedGeneration));
            if (activeTimers.Remove(tileId, out var previousTimer))
            {
                previousTimer.Dispose();
            }

            activeTimers[tileId] = timer;
            timer.Start(TimeSpan.FromSeconds(interval));
        }
    }

    private void FireCycle(string tileId, long expectedGeneration)
    {
        ImageAsset? asset;
        lock (sync)
        {
            if (!IsCurrentGeneration(expectedGeneration))
            {
                return;
            }

            activeTimers.Remove(tileId, out var firedTimer);
            firedTimer?.Dispose();
            currentPaths.TryGetValue(tileId, out var currentPath);
            asset = pool.RandomAsset(currentPath, random);
        }

        if (asset is null)
        {
            ScheduleNextCycle(tileId, initial: false, expectedGeneration);
            return;
        }

        schedulerDelegate.Preload(tileId, asset, succeeded =>
        {
            if (succeeded)
            {
                lock (sync)
                {
                    if (!IsCurrentGeneration(expectedGeneration))
                    {
                        return;
                    }

                    currentPaths[tileId] = asset.Path;
                }

                schedulerDelegate.SwapTo(tileId, asset);
            }

            ScheduleNextCycle(tileId, initial: false, expectedGeneration);
        });
    }

    private bool IsCurrentGeneration(long expectedGeneration) =>
        isStarted && generation == expectedGeneration;
}
