using TotallyTiles.Engine.Content;

namespace TotallyTiles.Engine.Tests.Content;

public sealed class FolderWatcherTests : IDisposable
{
    private readonly string rootPath = Path.Combine(Path.GetTempPath(), Guid.NewGuid().ToString("N"));

    [Fact]
    public void WatcherRescansAfterFileChangesAndStops()
    {
        Directory.CreateDirectory(rootPath);
        using var changed = new ManualResetEventSlim();
        IReadOnlyList<ImageAsset>? receivedAssets = null;
        Exception? receivedError = null;
        using var watcher = new FolderWatcher(
            rootPath,
            assets =>
            {
                receivedAssets = assets;
                changed.Set();
            },
            exception => receivedError = exception);

        watcher.Start();
        File.WriteAllBytes(Path.Combine(rootPath, "new.jpg"), []);

        Assert.True(changed.Wait(TimeSpan.FromSeconds(5)));
        Assert.Null(receivedError);
        Assert.Contains(receivedAssets!, asset => Path.GetFileName(asset.Path) == "new.jpg");

        watcher.Stop();
        Assert.False(watcher.IsWatching);
    }

    [Fact]
    public void StartReportsMissingCollectionFolder()
    {
        using var watcher = new FolderWatcher(rootPath, _ => { }, _ => { });

        Assert.Throws<DirectoryNotFoundException>(watcher.Start);
    }

    public void Dispose()
    {
        if (Directory.Exists(rootPath))
        {
            Directory.Delete(rootPath, recursive: true);
        }
    }
}
