using TotallyTiles.Engine.Content;
using TotallyTiles.Engine.Scheduling;
using TotallyTiles.Engine.Transitions;

namespace TotallyTiles.Engine.Tests.Scheduling;

public sealed class TileSchedulerTests
{
    [Fact]
    public void StartSchedulesOneInitialTimerPerTile()
    {
        var fixture = new SchedulerFixture();
        fixture.Scheduler.Start();

        Assert.Equal(2, fixture.TimerFactory.Timers.Count);
        Assert.All(fixture.TimerFactory.Timers, timer =>
            Assert.Equal(TimeSpan.FromSeconds(1.3), timer.Interval));
    }

    [Fact]
    public void TimerPreloadsBeforeSwappingAndSchedulesAnotherCycle()
    {
        var fixture = new SchedulerFixture();
        fixture.Scheduler.Start();

        fixture.TimerFactory.Timers[0].Fire();

        Assert.Equal(["preload:tile-a", "swap:tile-a"], fixture.Delegate.Events);
        Assert.Equal(3, fixture.TimerFactory.Timers.Count);
        Assert.InRange(
            fixture.TimerFactory.Timers[2].Interval.TotalSeconds,
            TimingSettings.Default.SwapIntervalMinSeconds,
            TimingSettings.Default.SwapIntervalMaxSeconds);
    }

    [Fact]
    public void FailedPreloadDoesNotSwapButReschedules()
    {
        var fixture = new SchedulerFixture { PreloadSucceeds = false };
        fixture.Scheduler.Start();

        fixture.TimerFactory.Timers[0].Fire();

        Assert.Equal(["preload:tile-a"], fixture.Delegate.Events);
        Assert.Equal(3, fixture.TimerFactory.Timers.Count);
    }

    [Fact]
    public void StopDisposesTimersAndIgnoresPendingPreloadCompletion()
    {
        var fixture = new SchedulerFixture { CompletePreloadImmediately = false };
        fixture.Scheduler.Start();
        var firstTimer = fixture.TimerFactory.Timers[0];
        firstTimer.Fire();
        fixture.Scheduler.Stop();
        fixture.Delegate.CompletePreload(true);

        Assert.True(firstTimer.IsDisposed);
        Assert.Equal(["preload:tile-a"], fixture.Delegate.Events);
        Assert.DoesNotContain(fixture.TimerFactory.Timers, timer => !timer.IsDisposed);
    }

    private sealed class SchedulerFixture
    {
        public SchedulerFixture()
        {
            var pool = new ImagePool([new ImageAsset("one", Path.GetFullPath("photo.jpg"))]);
            Scheduler = new TileScheduler(
                ["tile-a", "tile-b"],
                pool,
                TimingSettings.Default,
                Delegate,
                TimerFactory,
                new Random(123));
        }

        public RecordingSchedulerDelegate Delegate { get; } = new();

        public RecordingTimerFactory TimerFactory { get; } = new();

        public TileScheduler Scheduler { get; }

        public bool PreloadSucceeds
        {
            get => Delegate.PreloadSucceeds;
            init => Delegate.PreloadSucceeds = value;
        }

        public bool CompletePreloadImmediately
        {
            get => Delegate.CompleteImmediately;
            init => Delegate.CompleteImmediately = value;
        }
    }

    private sealed class RecordingTimerFactory : ITileSchedulerTimerFactory
    {
        public List<RecordingTimer> Timers { get; } = [];

        public ITileSchedulerTimer Create(Action callback)
        {
            var timer = new RecordingTimer(callback);
            Timers.Add(timer);
            return timer;
        }
    }

    private sealed class RecordingTimer(Action callback) : ITileSchedulerTimer
    {
        public TimeSpan Interval { get; private set; }

        public bool IsDisposed { get; private set; }

        public void Start(TimeSpan interval) => Interval = interval;

        public void Fire()
        {
            if (!IsDisposed)
            {
                callback();
            }
        }

        public void Dispose() => IsDisposed = true;
    }

    private sealed class RecordingSchedulerDelegate : ITileSchedulerDelegate
    {
        private Action<bool>? pendingCompletion;

        public List<string> Events { get; } = [];

        public bool PreloadSucceeds { get; set; } = true;

        public bool CompleteImmediately { get; set; } = true;

        public void Preload(string tileId, ImageAsset asset, Action<bool> completion)
        {
            Events.Add($"preload:{tileId}");
            if (CompleteImmediately)
            {
                completion(PreloadSucceeds);
            }
            else
            {
                pendingCompletion = completion;
            }
        }

        public void SwapTo(string tileId, ImageAsset asset) => Events.Add($"swap:{tileId}");

        public void CompletePreload(bool succeeded) => pendingCompletion?.Invoke(succeeded);
    }
}
