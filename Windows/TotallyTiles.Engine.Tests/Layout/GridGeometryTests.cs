using TotallyTiles.Engine.Layout;

namespace TotallyTiles.Engine.Tests.Layout;

public sealed class GridGeometryTests
{
    [Fact]
    public void ResolveScalesCellsUsingTopLeftScreenCoordinates()
    {
        var preset = new LayoutPreset(
            "split",
            "Split",
            [
                new GridCell(0, 0, 0.5, 0.5),
                new GridCell(0.5, 0.5, 0.5, 0.5)
            ]);

        var rects = GridGeometry.Resolve(preset, 2000, 1000);

        Assert.Equal(new ResolvedRect(0, 0, 1000, 500), rects[0]);
        Assert.Equal(new ResolvedRect(1000, 500, 1000, 500), rects[1]);
    }
}
