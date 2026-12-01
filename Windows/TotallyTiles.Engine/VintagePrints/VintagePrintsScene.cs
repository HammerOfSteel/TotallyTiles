namespace TotallyTiles.Engine.VintagePrints;

public sealed record VintagePrintsScene(
    IReadOnlyList<PrintPlacement> Prints,
    IReadOnlyList<string> AssetPaths);
