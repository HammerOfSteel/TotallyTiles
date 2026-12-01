using TotallyTiles.Engine.Transitions;

namespace TotallyTiles.Engine.Tests.Transitions;

public sealed class TimingSettingsTests
{
    [Fact]
    public void DefaultsMatchMacTimingSettings()
    {
        Assert.Equal(7.0, TimingSettings.Default.SwapIntervalMinSeconds);
        Assert.Equal(14.0, TimingSettings.Default.SwapIntervalMaxSeconds);
        Assert.Equal(1.4, TimingSettings.Default.FadeDurationSeconds);
        Assert.Equal(1.3, TimingSettings.Default.InitialStaggerSeconds);
        Assert.Equal(1.0, TimingSettings.Default.AnimationSpeedMultiplier);
    }

    [Fact]
    public void EffectiveDurationsRespectAnimationSpeed()
    {
        var settings = TimingSettings.Default with { AnimationSpeedMultiplier = 2.0 };

        Assert.Equal(0.7, settings.EffectiveFadeDuration());
        Assert.Equal(7.0, settings.EffectiveMaxSwapInterval());
    }

    [Fact]
    public void RandomizedSwapIntervalIsWithinScaledBounds()
    {
        var settings = TimingSettings.Default with { AnimationSpeedMultiplier = 2.0 };
        var random = new Random(1234);

        for (var index = 0; index < 200; index++)
        {
            var interval = settings.RandomizedSwapInterval(random);
            Assert.InRange(interval, 3.5, 7.0);
        }
    }

    [Fact]
    public void TransitionStylesAndWallpaperModesMatchMacCases()
    {
        Assert.Equal(
            ["Crossfade", "Slide", "KenBurns", "BlurDissolve"],
            Enum.GetNames<TransitionStyle>());
        Assert.Equal(
            ["MasonryGrid", "VintagePrints"],
            Enum.GetNames<WallpaperMode>());
    }
}
