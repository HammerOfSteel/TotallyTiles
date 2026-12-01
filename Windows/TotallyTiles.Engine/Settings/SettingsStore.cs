using System.Text.Json;
using System.Text.Json.Serialization;
using TotallyTiles.Engine.Transitions;

namespace TotallyTiles.Engine.Settings;

public sealed class SettingsStore
{
    private const int CurrentSchemaVersion = 1;
    private static readonly JsonSerializerOptions SerializerOptions = CreateSerializerOptions();
    private readonly string filePath;

    public SettingsStore(string filePath)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(filePath);
        this.filePath = Path.GetFullPath(filePath);
        Settings = File.Exists(this.filePath)
            ? ReadSettings(this.filePath)
            : PersistedSettings.Default;
    }

    public PersistedSettings Settings { get; private set; }

    public string FilePath => filePath;

    public void Update(PersistedSettings settings)
    {
        ArgumentNullException.ThrowIfNull(settings);
        settings.Validate();
        Settings = settings;
    }

    public void Reload()
    {
        Settings = File.Exists(filePath)
            ? ReadSettings(filePath)
            : PersistedSettings.Default;
    }

    public void Save()
    {
        Settings.Validate();
        var directory = Path.GetDirectoryName(filePath)
            ?? throw new InvalidOperationException("The settings path has no parent directory.");
        Directory.CreateDirectory(directory);

        var temporaryPath = $"{filePath}.{Guid.NewGuid():N}.tmp";
        try
        {
            using (var stream = new FileStream(
                       temporaryPath,
                       FileMode.CreateNew,
                       FileAccess.Write,
                       FileShare.None,
                       bufferSize: 4096,
                       FileOptions.WriteThrough))
            {
                JsonSerializer.Serialize(
                    stream,
                    new SettingsDocument(CurrentSchemaVersion, Settings),
                    SerializerOptions);
                stream.Flush(flushToDisk: true);
            }

            File.Move(temporaryPath, filePath, overwrite: true);
        }
        finally
        {
            if (File.Exists(temporaryPath))
            {
                File.Delete(temporaryPath);
            }
        }
    }

    private static PersistedSettings ReadSettings(string path)
    {
        try
        {
            using var stream = File.OpenRead(path);
            var document = JsonSerializer.Deserialize<SettingsDocument>(stream, SerializerOptions)
                ?? throw new InvalidDataException("The settings document is empty.");
            if (document.SchemaVersion != CurrentSchemaVersion)
            {
                throw new InvalidDataException(
                    $"Settings schema version {document.SchemaVersion} is not supported.");
            }

            var settings = document.Settings
                ?? throw new InvalidDataException("The settings document has no settings object.");
            settings.Validate();
            return settings;
        }
        catch (JsonException exception)
        {
            throw new InvalidDataException(
                $"Settings file '{path}' is malformed; the original file was left unchanged.",
                exception);
        }
    }

    private static JsonSerializerOptions CreateSerializerOptions()
    {
        var options = new JsonSerializerOptions
        {
            PropertyNameCaseInsensitive = true,
            PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
            WriteIndented = true
        };
        options.Converters.Add(new JsonStringEnumConverter<TransitionStyle>(JsonNamingPolicy.CamelCase));
        options.Converters.Add(new JsonStringEnumConverter<WallpaperMode>(JsonNamingPolicy.CamelCase));
        return options;
    }

    private sealed record SettingsDocument(int SchemaVersion, PersistedSettings? Settings);
}
