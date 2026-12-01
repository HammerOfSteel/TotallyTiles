namespace TotallyTiles.Engine.Scheduling;

public interface ITileSchedulerTimer : IDisposable
{
    void Start(TimeSpan interval);
}

public interface ITileSchedulerTimerFactory
{
    ITileSchedulerTimer Create(Action callback);
}

public sealed class ThreadingTileSchedulerTimerFactory : ITileSchedulerTimerFactory
{
    public ITileSchedulerTimer Create(Action callback) => new ThreadingTileSchedulerTimer(callback);

    private sealed class ThreadingTileSchedulerTimer : ITileSchedulerTimer
    {
        private readonly Action callback;
        private readonly Timer timer;

        public ThreadingTileSchedulerTimer(Action callback)
        {
            ArgumentNullException.ThrowIfNull(callback);
            this.callback = callback;
            timer = new Timer(_ => this.callback(), null, Timeout.InfiniteTimeSpan, Timeout.InfiniteTimeSpan);
        }

        public void Start(TimeSpan interval)
        {
            if (interval < TimeSpan.Zero)
            {
                throw new ArgumentOutOfRangeException(nameof(interval));
            }

            timer.Change(interval, Timeout.InfiniteTimeSpan);
        }

        public void Dispose() => timer.Dispose();
    }
}
