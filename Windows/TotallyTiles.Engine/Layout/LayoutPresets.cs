namespace TotallyTiles.Engine.Layout;

public static class LayoutPresets
{
    public static LayoutPreset ClassicMasonry { get; } = Create(
        "classic-masonry",
        "Classic Masonry",
        [
            new(0.00, 0.00, 0.22, 0.55),
            new(0.00, 0.55, 0.22, 0.45),
            new(0.22, 0.00, 0.34, 0.32),
            new(0.56, 0.00, 0.22, 0.32),
            new(0.22, 0.32, 0.56, 0.40),
            new(0.78, 0.00, 0.22, 0.72),
            new(0.22, 0.72, 0.36, 0.28),
            new(0.58, 0.72, 0.42, 0.28)
        ]);

    public static LayoutPreset UniformGrid { get; } = CreateUniformGrid("uniform-grid", 4, 3, columnsFirst: false);

    public static LayoutPreset Columns { get; } = CreateUniformGrid("columns", 4, 3, columnsFirst: true);

    public static LayoutPreset AsymmetricGrid { get; } = Create(
        "asymmetric-grid",
        "Asymmetric Grid",
        [
            new(0.00, 0.00, 0.65, 0.60),
            new(0.65, 0.00, 0.35, 0.60),
            new(0.00, 0.60, 0.35, 0.40),
            new(0.35, 0.60, 0.65, 0.40)
        ]);

    public static LayoutPreset HeroAndThumbnails { get; } = Create(
        "hero-thumbnails",
        "Hero + Thumbnails",
        [
            new(0.00, 0.00, 0.75, 1.00),
            new(0.75, 0.00, 0.25, 0.25),
            new(0.75, 0.25, 0.25, 0.25),
            new(0.75, 0.50, 0.25, 0.25),
            new(0.75, 0.75, 0.25, 0.25)
        ]);

    public static IReadOnlyList<LayoutPreset> All { get; } = Array.AsReadOnly(
    [
        ClassicMasonry,
        UniformGrid,
        Columns,
        AsymmetricGrid,
        HeroAndThumbnails
    ]);

    private static LayoutPreset CreateUniformGrid(string id, int columns, int rows, bool columnsFirst)
    {
        var cells = new GridCell[columns * rows];
        var index = 0;
        if (columnsFirst)
        {
            for (var column = 0; column < columns; column++)
            {
                for (var row = 0; row < rows; row++)
                {
                    cells[index++] = CreateGridCell(column, row, columns, rows);
                }
            }
        }
        else
        {
            for (var row = 0; row < rows; row++)
            {
                for (var column = 0; column < columns; column++)
                {
                    cells[index++] = CreateGridCell(column, row, columns, rows);
                }
            }
        }

        var name = id == "uniform-grid" ? "Uniform Grid" : "Columns";
        return new LayoutPreset(id, name, Array.AsReadOnly(cells));
    }

    private static GridCell CreateGridCell(int column, int row, int columns, int rows) =>
        new((double)column / columns, (double)row / rows, 1.0 / columns, 1.0 / rows);

    private static LayoutPreset Create(string id, string name, GridCell[] cells) =>
        new(id, name, Array.AsReadOnly(cells));
}
