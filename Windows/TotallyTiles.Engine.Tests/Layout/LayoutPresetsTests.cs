using TotallyTiles.Engine.Layout;

namespace TotallyTiles.Engine.Tests.Layout;

public sealed class LayoutPresetsTests
{
    [Fact]
    public void AllPresetsMatchMacIdentifiersAndCoverTheFullArea()
    {
        Assert.Equal(
            ["classic-masonry", "uniform-grid", "columns", "asymmetric-grid", "hero-thumbnails"],
            LayoutPresets.All.Select(preset => preset.Id));

        foreach (var preset in LayoutPresets.All)
        {
            Assert.NotEmpty(preset.Cells);
            var totalArea = preset.Cells.Sum(cell => cell.Width * cell.Height);
            Assert.InRange(totalArea, 0.98, 1.02);
        }
    }

    [Fact]
    public void PresetTileCountsMatchMacLayouts()
    {
        Assert.Equal(8, LayoutPresets.ClassicMasonry.Cells.Count);
        Assert.Equal(12, LayoutPresets.UniformGrid.Cells.Count);
        Assert.Equal(12, LayoutPresets.Columns.Cells.Count);
        Assert.Equal(4, LayoutPresets.AsymmetricGrid.Cells.Count);
        Assert.Equal(5, LayoutPresets.HeroAndThumbnails.Cells.Count);
    }

    [Fact]
    public void UniformGridAndColumnsPreserveTheirMacCellOrdering()
    {
        Assert.Equal(new GridCell(0.25, 0, 0.25, 1.0 / 3), LayoutPresets.UniformGrid.Cells[1]);
        Assert.Equal(new GridCell(0, 1.0 / 3, 0.25, 1.0 / 3), LayoutPresets.Columns.Cells[1]);
    }
}
