using TotallyTiles.Engine.Content;

namespace TotallyTiles.Engine.Tests.Content;

public sealed class FolderScannerTests : IDisposable
{
    private readonly string rootPath = Path.Combine(Path.GetTempPath(), Guid.NewGuid().ToString("N"));

    [Fact]
    public void ScanFindsSupportedFormatsRecursivelyAndIgnoresCase()
    {
        Directory.CreateDirectory(Path.Combine(rootPath, "nested"));
        File.WriteAllBytes(Path.Combine(rootPath, "a.jpg"), []);
        File.WriteAllBytes(Path.Combine(rootPath, "nested", "b.PNG"), []);
        File.WriteAllBytes(Path.Combine(rootPath, "nested", "c.heic"), []);
        File.WriteAllBytes(Path.Combine(rootPath, "d.jpeg"), []);
        File.WriteAllBytes(Path.Combine(rootPath, "e.gif"), []);
        File.WriteAllBytes(Path.Combine(rootPath, "f.webp"), []);
        File.WriteAllBytes(Path.Combine(rootPath, "notes.txt"), []);

        var assets = FolderScanner.Scan(rootPath);

        Assert.Equal(6, assets.Count);
        Assert.Equal(
            assets.Select(asset => asset.Path).OrderBy(path => path, StringComparer.OrdinalIgnoreCase),
            assets.Select(asset => asset.Path));
    }

    [Fact]
    public void ScanReportsMissingCollectionFolder()
    {
        var exception = Assert.Throws<DirectoryNotFoundException>(() => FolderScanner.Scan(rootPath));

        Assert.Contains(rootPath, exception.Message);
    }

    public void Dispose()
    {
        if (Directory.Exists(rootPath))
        {
            Directory.Delete(rootPath, recursive: true);
        }
    }
}
