namespace TotallyTiles.Engine.Layout;

public static class AutoMasonryPacker
{
    public static IReadOnlyDictionary<string, GridCell> Pack(
        IReadOnlyList<AspectRatioItem> items,
        int columnCount)
    {
        ArgumentNullException.ThrowIfNull(items);
        if (columnCount <= 0 || items.Count == 0)
        {
            return new Dictionary<string, GridCell>();
        }

        var columnWidth = 1.0 / columnCount;
        var columnHeights = new double[columnCount];
        var placements = new (string Id, int Column, double Y, double Height)[items.Count];

        for (var itemIndex = 0; itemIndex < items.Count; itemIndex++)
        {
            var targetColumn = 0;
            for (var column = 1; column < columnCount; column++)
            {
                if (columnHeights[column] < columnHeights[targetColumn])
                {
                    targetColumn = column;
                }
            }

            var item = items[itemIndex];
            var aspectRatio = item.AspectRatio > 0 ? item.AspectRatio : 1.0;
            var height = columnWidth / aspectRatio;
            placements[itemIndex] = (item.Id, targetColumn, columnHeights[targetColumn], height);
            columnHeights[targetColumn] += height;
        }

        var tallestColumn = columnHeights.Max();
        var normalizer = tallestColumn > 0 ? 1.0 / tallestColumn : 1.0;
        var result = new Dictionary<string, GridCell>(items.Count, StringComparer.Ordinal);
        foreach (var placement in placements)
        {
            result[placement.Id] = new GridCell(
                placement.Column * columnWidth,
                placement.Y * normalizer,
                columnWidth,
                placement.Height * normalizer);
        }

        return result;
    }
}
