namespace TotallyTiles.Engine.Content;

public sealed class FolderWatcher : IDisposable
{
    private static readonly TimeSpan RescanDebounce = TimeSpan.FromMilliseconds(200);
    private readonly object sync = new();
    private readonly string rootPath;
    private readonly Action<IReadOnlyList<ImageAsset>> onChange;
    private readonly Action<Exception> onError;
    private FileSystemWatcher? watcher;
    private Timer? debounceTimer;
    private bool isWatching;
    private bool isDegraded;
    private bool disposed;

    public FolderWatcher(
        string rootPath,
        Action<IReadOnlyList<ImageAsset>> onChange,
        Action<Exception> onError)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(rootPath);
        ArgumentNullException.ThrowIfNull(onChange);
        ArgumentNullException.ThrowIfNull(onError);
        this.rootPath = Path.GetFullPath(rootPath);
        this.onChange = onChange;
        this.onError = onError;
    }

    public bool IsWatching
    {
        get
        {
            lock (sync)
            {
                return isWatching;
            }
        }
    }

    public bool IsDegraded
    {
        get
        {
            lock (sync)
            {
                return isDegraded;
            }
        }
    }

    public void Start()
    {
        lock (sync)
        {
            ObjectDisposedException.ThrowIf(disposed, this);
            if (isWatching)
            {
                return;
            }

            if (!Directory.Exists(rootPath))
            {
                throw new DirectoryNotFoundException($"Collection folder does not exist: {rootPath}");
            }

            watcher = CreateWatcher();
            watcher.EnableRaisingEvents = true;
            isWatching = true;
        }
    }

    public void Stop()
    {
        lock (sync)
        {
            StopLocked();
        }
    }

    public void Dispose()
    {
        lock (sync)
        {
            if (disposed)
            {
                return;
            }

            disposed = true;
            StopLocked();
            debounceTimer?.Dispose();
            debounceTimer = null;
        }
    }

    private FileSystemWatcher CreateWatcher()
    {
        var result = new FileSystemWatcher(rootPath)
        {
            IncludeSubdirectories = true,
            NotifyFilter = NotifyFilters.FileName |
                NotifyFilters.DirectoryName |
                NotifyFilters.LastWrite |
                NotifyFilters.Size |
                NotifyFilters.CreationTime
        };
        result.Changed += OnFilesystemChanged;
        result.Created += OnFilesystemChanged;
        result.Deleted += OnFilesystemChanged;
        result.Renamed += OnFilesystemRenamed;
        result.Error += OnFilesystemError;
        return result;
    }

    private void OnFilesystemChanged(object sender, FileSystemEventArgs args) => ScheduleRescan();

    private void OnFilesystemRenamed(object sender, RenamedEventArgs args) => ScheduleRescan();

    private void OnFilesystemError(object sender, ErrorEventArgs args)
    {
        var exception = args.GetException();
        lock (sync)
        {
            isDegraded = true;
        }

        ScheduleRescan();
        onError(exception);
    }

    private void ScheduleRescan()
    {
        lock (sync)
        {
            if (!isWatching || disposed)
            {
                return;
            }

            debounceTimer ??= new Timer(Rescan, null, Timeout.InfiniteTimeSpan, Timeout.InfiniteTimeSpan);
            debounceTimer.Change(RescanDebounce, Timeout.InfiniteTimeSpan);
        }
    }

    private void Rescan(object? state)
    {
        lock (sync)
        {
            if (!isWatching || disposed)
            {
                return;
            }
        }

        try
        {
            onChange(FolderScanner.Scan(rootPath));
        }
        catch (IOException exception)
        {
            MarkDegraded(exception);
        }
        catch (UnauthorizedAccessException exception)
        {
            MarkDegraded(exception);
        }
    }

    private void MarkDegraded(Exception exception)
    {
        lock (sync)
        {
            isDegraded = true;
        }

        onError(exception);
    }

    private void StopLocked()
    {
        if (!isWatching)
        {
            return;
        }

        isWatching = false;
        debounceTimer?.Change(Timeout.Infinite, Timeout.Infinite);
        if (watcher is not null)
        {
            watcher.EnableRaisingEvents = false;
            watcher.Dispose();
            watcher = null;
        }
    }
}
