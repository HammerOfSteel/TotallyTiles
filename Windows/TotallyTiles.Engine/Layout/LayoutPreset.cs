namespace TotallyTiles.Engine.Layout;

public sealed record LayoutPreset(string Id, string Name, IReadOnlyList<GridCell> Cells);
