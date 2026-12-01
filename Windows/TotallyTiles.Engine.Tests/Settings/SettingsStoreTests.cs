using System.Text.Json;
using TotallyTiles.Engine.Content;
using TotallyTiles.Engine.Settings;
using TotallyTiles.Engine.Transitions;

namespace TotallyTiles.Engine.Tests.Settings;

public sealed class SettingsStoreTests : IDisposable
{
    private readonly string directory = Path.Combine(Path.GetTempPath(), Guid.NewGuid().ToString("N"));
    private string FilePath => Path.Combine(directory, "settings.json");

    [Fact]
    public void MissingFileUsesDefaults()
    {
        var store = new SettingsStore(FilePath);

        Assert.Equal(PersistedSettings.Default, store.Settings);
        Assert.Equal(TotallyTiles.Engine.WallpaperMode.VintagePrints, store.Settings.WallpaperMode);
    }

    [Fact]
    public void SaveAndReloadRoundTripWindowsCollectionPathsAndSettings()
    {
        var store = new SettingsStore(FilePath);
        var collection = new PhotoCollection(Guid.NewGuid(), "Photos", @"C:\Users\Alice\Pictures");
        store.Update(PersistedSettings.Default with
        {
            Collections = [collection],
            ActiveCollectionId = collection.Id,
            ActiveLayoutPresetId = "columns",
            TransitionStyle = TransitionStyle.Slide,
            PauseOnBattery = false
        });

        store.Save();
        var reloaded = new SettingsStore(FilePath);

        Assert.Equal(collection, Assert.Single(reloaded.Settings.Collections));
        Assert.Equal(collection.Id, reloaded.Settings.ActiveCollectionId);
        Assert.Equal("columns", reloaded.Settings.ActiveLayoutPresetId);
        Assert.Equal(TransitionStyle.Slide, reloaded.Settings.TransitionStyle);
        Assert.False(reloaded.Settings.PauseOnBattery);

        using var document = JsonDocument.Parse(File.ReadAllText(FilePath));
        Assert.Equal(1, document.RootElement.GetProperty("schemaVersion").GetInt32());
        Assert.Equal("slide", document.RootElement.GetProperty("settings")
            .GetProperty("transitionStyle").GetString());
    }

    [Fact]
    public void MalformedSettingsArePreservedAndReported()
    {
        Directory.CreateDirectory(directory);
        File.WriteAllText(FilePath, "{ malformed settings");

        var exception = Assert.Throws<InvalidDataException>(() => new SettingsStore(FilePath));

        Assert.Contains("left unchanged", exception.Message);
        Assert.Equal("{ malformed settings", File.ReadAllText(FilePath));
    }

    [Fact]
    public void UpdateRejectsOutOfRangeTiming()
    {
        var store = new SettingsStore(FilePath);
        var invalidTiming = TimingSettings.Default with { AnimationSpeedMultiplier = double.NaN };

        Assert.Throws<InvalidDataException>(() =>
            store.Update(PersistedSettings.Default with { Timing = invalidTiming }));
    }

    public void Dispose()
    {
        if (Directory.Exists(directory))
        {
            Directory.Delete(directory, recursive: true);
        }
    }
}
