using TotallyTiles.Engine.Content;
using TotallyTiles.Engine.Layout;
using TotallyTiles.Engine.Transitions;
using TotallyTiles.Engine.VintagePrints;

namespace TotallyTiles.Engine.Settings;

public sealed record PersistedSettings(
    IReadOnlyList<PhotoCollection> Collections,
    Guid? ActiveCollectionId,
    string ActiveLayoutPresetId,
    bool AutoMasonryEnabled,
    int AutoMasonryColumnCount,
    TransitionStyle TransitionStyle,
    TimingSettings Timing,
    WallpaperMode WallpaperMode,
    VintagePrintsSettings VintagePrints,
    bool PauseOnBattery,
    bool PauseWhenNotVisible,
    bool LaunchAtLogin)
{
    public static PersistedSettings Default { get; } = new(
        Collections: Array.Empty<PhotoCollection>(),
        ActiveCollectionId: null,
        ActiveLayoutPresetId: "classic-masonry",
        AutoMasonryEnabled: false,
        AutoMasonryColumnCount: 4,
        TransitionStyle: TransitionStyle.Crossfade,
        Timing: TimingSettings.Default,
        WallpaperMode: WallpaperMode.VintagePrints,
        VintagePrints: VintagePrintsSettings.Default,
        PauseOnBattery: true,
        PauseWhenNotVisible: true,
        LaunchAtLogin: false);

    public void Validate()
    {
        if (Collections is null)
        {
            throw new InvalidDataException("The collection list is missing.");
        }

        if (Collections.Any(collection =>
                collection is null ||
                collection.Id == Guid.Empty ||
                string.IsNullOrWhiteSpace(collection.Name) ||
                string.IsNullOrWhiteSpace(collection.Path)))
        {
            throw new InvalidDataException("Each collection must have an ID, name, and folder path.");
        }

        if (Collections.Select(collection => collection.Id).Distinct().Count() != Collections.Count)
        {
            throw new InvalidDataException("Collection IDs must be unique.");
        }

        if (ActiveCollectionId is Guid activeId &&
            !Collections.Any(collection => collection.Id == activeId))
        {
            throw new InvalidDataException("The active collection ID does not exist in the collection list.");
        }

        if (!LayoutPresets.All.Any(preset => preset.Id == ActiveLayoutPresetId))
        {
            throw new InvalidDataException($"Unknown layout preset ID: {ActiveLayoutPresetId}.");
        }

        if (AutoMasonryColumnCount is < 2 or > 8)
        {
            throw new InvalidDataException("Auto-Masonry column count must be between 2 and 8.");
        }

        if (!Enum.IsDefined(TransitionStyle) || !Enum.IsDefined(WallpaperMode))
        {
            throw new InvalidDataException("A wallpaper mode or transition style is not supported.");
        }

        if (Timing is null ||
            !double.IsFinite(Timing.SwapIntervalMinSeconds) ||
            !double.IsFinite(Timing.SwapIntervalMaxSeconds) ||
            !double.IsFinite(Timing.FadeDurationSeconds) ||
            !double.IsFinite(Timing.InitialStaggerSeconds) ||
            !double.IsFinite(Timing.AnimationSpeedMultiplier) ||
            Timing.SwapIntervalMinSeconds is < 2 or > 30 ||
            Timing.SwapIntervalMaxSeconds is < 2 or > 60 ||
            Timing.SwapIntervalMinSeconds > Timing.SwapIntervalMaxSeconds ||
            Timing.FadeDurationSeconds is < 0.2 or > 4.0 ||
            Timing.InitialStaggerSeconds is < 0 or > 5.0 ||
            Timing.AnimationSpeedMultiplier is < 0.25 or > 4.0)
        {
            throw new InvalidDataException("Transition timing settings are outside supported limits.");
        }

        if (VintagePrints is null ||
            !double.IsFinite(VintagePrints.SceneDurationSeconds) ||
            VintagePrints.SceneDurationSeconds is < 5 or > 60)
        {
            throw new InvalidDataException("Vintage Prints scene duration must be between 5 and 60 seconds.");
        }
    }
}
