namespace TotallyTiles.Engine.VintagePrints;

public sealed record VintagePrintsSettings(double SceneDurationSeconds)
{
    public static VintagePrintsSettings Default { get; } = new(SceneDurationSeconds: 15.0);
}
