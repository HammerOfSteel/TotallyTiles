using TotallyTiles.Engine.Layout;

namespace TotallyTiles.Engine.Tests.Layout;

public sealed class AutoMasonryPackerTests
{
    [Fact]
    public void PackAssignsEveryInputAndUsesLeastTallColumn()
    {
        var items = new[]
        {
            new AspectRatioItem("a", 1.0),
            new AspectRatioItem("b", 1.5),
            new AspectRatioItem("c", 0.75),
            new AspectRatioItem("d", 2.0)
        };

        var cells = AutoMasonryPacker.Pack(items, 2);

        Assert.Equal(items.Length, cells.Count);
        Assert.Equal(0, cells["a"].X);
        Assert.Equal(0.5, cells["b"].X);
        Assert.Equal(1.0 / 3.0, cells["c"].Y);
        Assert.Equal(0.5, cells["d"].Y);
    }

    [Fact]
    public void PackReturnsEmptyForEmptyInputOrInvalidColumnCount()
    {
        Assert.Empty(AutoMasonryPacker.Pack([], 2));
        Assert.Empty(AutoMasonryPacker.Pack([new AspectRatioItem("a", 1)], 0));
    }

    [Fact]
    public void PackFallsBackToSquareForNonPositiveAspectRatio()
    {
        var cells = AutoMasonryPacker.Pack([new AspectRatioItem("square", 0)], 1);

        Assert.Equal(new GridCell(0, 0, 1, 1), cells["square"]);
    }

    [Fact]
    public void PackBreaksEqualHeightTiesUsingTheFirstColumn()
    {
        var cells = AutoMasonryPacker.Pack(
            [
                new AspectRatioItem("a", 1),
                new AspectRatioItem("b", 1),
                new AspectRatioItem("c", 1)
            ],
            2);

        Assert.Equal(0, cells["c"].X);
    }
}
