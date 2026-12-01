using TotallyTiles.Engine.VintagePrints;

namespace TotallyTiles.Engine.Tests.VintagePrints;

public sealed class VintagePrintsSettingsTests
{
    [Fact]
    public void DefaultSceneDurationMatchesMacSettings()
    {
        Assert.Equal(15.0, VintagePrintsSettings.Default.SceneDurationSeconds);
    }
}
