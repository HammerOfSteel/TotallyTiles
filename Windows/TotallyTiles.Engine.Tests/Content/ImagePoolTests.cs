using TotallyTiles.Engine.Content;

namespace TotallyTiles.Engine.Tests.Content;

public sealed class ImagePoolTests
{
    [Fact]
    public void AddDeduplicatesWindowsPathsWithoutCaseSensitivity()
    {
        var pool = new ImagePool();
        pool.Add(new ImageAsset("one", @"C:\photos\a.jpg"));
        pool.Add(new ImageAsset("two", @"c:\PHOTOS\A.jpg"));

        Assert.Single(pool.Assets);
    }

    [Fact]
    public void RemoveDropsMatchingAssetAndReplaceRebuildsPool()
    {
        var first = new ImageAsset("one", Path.GetFullPath("a.jpg"));
        var second = new ImageAsset("two", Path.GetFullPath("b.jpg"));
        var pool = new ImagePool([first, second]);

        pool.Remove(first.Path);
        pool.ReplaceAll([second]);

        Assert.Equal([second], pool.Assets);
    }

    [Fact]
    public void RandomAssetExcludesCurrentFileUnlessItIsTheOnlyChoice()
    {
        var first = new ImageAsset("one", Path.GetFullPath("a.jpg"));
        var second = new ImageAsset("two", Path.GetFullPath("b.jpg"));
        var pool = new ImagePool([first, second]);

        Assert.Equal(second, pool.RandomAsset(first.Path));
        pool.Remove(second.Path);
        Assert.Equal(first, pool.RandomAsset(first.Path));
        Assert.Null(new ImagePool().RandomAsset());
    }
}
