namespace TotallyTiles.Engine.Transitions;

public sealed record TimingSettings(
    double SwapIntervalMinSeconds,
    double SwapIntervalMaxSeconds,
    double FadeDurationSeconds,
    double InitialStaggerSeconds,
    double AnimationSpeedMultiplier)
{
    public static TimingSettings Default { get; } = new(
        SwapIntervalMinSeconds: 7.0,
        SwapIntervalMaxSeconds: 14.0,
        FadeDurationSeconds: 1.4,
        InitialStaggerSeconds: 1.3,
        AnimationSpeedMultiplier: 1.0);

    public double EffectiveFadeDuration() =>
        FadeDurationSeconds / AnimationSpeedMultiplier;

    public double RandomizedSwapInterval(Random? random = null)
    {
        var source = random ?? Random.Shared;
        var interval = SwapIntervalMinSeconds +
            source.NextDouble() * (SwapIntervalMaxSeconds - SwapIntervalMinSeconds);
        return interval / AnimationSpeedMultiplier;
    }

    public double EffectiveMaxSwapInterval() =>
        SwapIntervalMaxSeconds / AnimationSpeedMultiplier;
}
