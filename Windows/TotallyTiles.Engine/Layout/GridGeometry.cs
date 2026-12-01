namespace TotallyTiles.Engine.Layout;

public static class GridGeometry
{
    public static IReadOnlyList<ResolvedRect> Resolve(LayoutPreset preset, double screenWidth, double screenHeight)
    {
        ArgumentNullException.ThrowIfNull(preset);

        return Array.AsReadOnly(preset.Cells
            .Select(cell => new ResolvedRect(
                cell.X * screenWidth,
                cell.Y * screenHeight,
                cell.Width * screenWidth,
                cell.Height * screenHeight))
            .ToArray());
    }
}
