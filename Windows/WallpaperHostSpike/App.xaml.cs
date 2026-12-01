using System.Diagnostics;
using System.IO;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using TotallyTiles.Engine.Content;
using TotallyTiles.Engine.Settings;
using TotallyTiles.Engine.VintagePrints;

namespace WallpaperHostSpike;

public partial class App : Application
{
    private const double SceneCrossfadeDurationSeconds = 1.5;
    private DispatcherTimer? shutdownTimer;
    private DispatcherTimer? slideshowTimer;
    private DispatcherTimer? crossfadeTimer;
    private Stopwatch? crossfadeStopwatch;
    private NativeDesktopSurfaceHost? surfaceHost;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        ShutdownMode = ShutdownMode.OnExplicitShutdown;
        var inspectHidden = e.Args.Contains("--inspect-hidden", StringComparer.OrdinalIgnoreCase);
        var verifyWpfBitmap = e.Args.Contains("--verify-wpf-bitmap-offscreen", StringComparer.OrdinalIgnoreCase);
        var verifyPhotoPile = e.Args.Contains("--verify-vintage-prints-offscreen", StringComparer.OrdinalIgnoreCase);
        var testWpfBitmap = e.Args.Contains("--test-wpf-bitmap", StringComparer.OrdinalIgnoreCase);

        try
        {
            var desktopHost = DesktopSurfaceHost.DiscoverDesktopHost();
            var monitors = DesktopSurfaceHost.GetMonitorBounds();
            if (monitors.Count == 0)
            {
                throw new InvalidOperationException("Windows did not report any active monitors.");
            }

            if (verifyWpfBitmap)
            {
                surfaceHost = new NativeDesktopSurfaceHost(
                    desktopHost,
                    monitors,
                    inspectionMode: false,
                    bitmapRenderer: WpfBitmapRenderer.Render);
                surfaceHost.StartOffscreenRenderVerification();
                Shutdown();
                return;
            }

            if (verifyPhotoPile)
            {
                VerifyVintagePrintsRenderer();
                Shutdown();
                return;
            }

            if (testWpfBitmap)
            {
                var bitmapTestDurationSeconds = GetDurationSeconds(e.Args) ?? 90;
                surfaceHost = new NativeDesktopSurfaceHost(
                    desktopHost,
                    monitors,
                    inspectionMode: false,
                    bitmapRenderer: WpfBitmapRenderer.Render);
                surfaceHost.Start();
                StartShutdownTimer(e.Args, bitmapTestDurationSeconds);
                return;
            }

            if (inspectHidden)
            {
                surfaceHost = new NativeDesktopSurfaceHost(desktopHost, monitors, inspectionMode: true);
                surfaceHost.Start();
                Shutdown();
                return;
            }

            var durationSeconds = GetDurationSeconds(e.Args);
            var photosFolderOverride = GetPhotosFolderOverride(e.Args);
            var settingsStore = LoadOrCreateSettings(photosFolderOverride ?? GetDefaultPicturesFolder());
            var settings = settingsStore.Settings;
            if (settings.WallpaperMode != TotallyTiles.Engine.WallpaperMode.VintagePrints)
            {
                throw new InvalidOperationException(
                    "This Windows renderer prototype currently displays Vintage Prints mode. " +
                    "Change the wallpaper mode to Vintage Prints before running it.");
            }

            var activeCollection = settings.ActiveCollectionId is Guid activeId
                ? settings.Collections.FirstOrDefault(collection => collection.Id == activeId)
                : null;
            if (activeCollection is null)
            {
                throw new InvalidOperationException(
                    "No active photo collection is configured. Add a collection in settings before starting the wallpaper.");
            }

            var photosFolder = photosFolderOverride ?? activeCollection.Path;
            var photoAssets = FolderScanner.Scan(photosFolder).ToList();
            if (photoAssets.Count < 2)
            {
                throw new InvalidOperationException(
                    $"Vintage Prints needs at least two supported photos, but found {photoAssets.Count} in '{photosFolder}'.");
            }

            WriteDiagnostic(
                $"Starting Vintage Prints from '{photosFolder}' with {photoAssets.Count} supported files; " +
                $"scene duration {settings.VintagePrints.SceneDurationSeconds:0.#} seconds.");
            var initialScene = LoadNextVintageScene(photoAssets);
            surfaceHost = new NativeDesktopSurfaceHost(
                desktopHost,
                monitors,
                inspectionMode: false,
                bitmapRenderer: CreateRenderer(initialScene));
            surfaceHost.Start();
            StartVintagePrintsSlideshow(photoAssets, settings.VintagePrints.SceneDurationSeconds);
            StartShutdownTimer(e.Args, durationSeconds);
        }
        catch (Exception ex) when (
            ex is InvalidOperationException or
            IOException or
            UnauthorizedAccessException or
            NotSupportedException)
        {
            surfaceHost?.Dispose();
            ReportFailure(ex, !(inspectHidden || verifyWpfBitmap || verifyPhotoPile));
            Shutdown(-1);
        }
        catch (System.ComponentModel.Win32Exception ex)
        {
            surfaceHost?.Dispose();
            ReportFailure(ex, !(inspectHidden || verifyWpfBitmap || verifyPhotoPile));
            Shutdown(-1);
        }
        catch (ArgumentException ex)
        {
            surfaceHost?.Dispose();
            ReportFailure(ex, !(inspectHidden || verifyWpfBitmap || verifyPhotoPile));
            Shutdown(-1);
        }
    }

    protected override void OnExit(ExitEventArgs e)
    {
        shutdownTimer?.Stop();
        slideshowTimer?.Stop();
        crossfadeTimer?.Stop();
        crossfadeStopwatch?.Stop();
        surfaceHost?.Dispose();
        base.OnExit(e);
    }

    private static void ReportFailure(Exception exception, bool showDialog)
    {
        var message = $"{DateTimeOffset.Now:O}{Environment.NewLine}{exception}{Environment.NewLine}";
        var logPath = Path.Combine(Path.GetTempPath(), "TotallyTilesWallpaperHostSpike.log");
        File.AppendAllText(logPath, message);
        if (showDialog)
        {
            MessageBox.Show(exception.Message, "TotallyTiles Windows Preview failed", MessageBoxButton.OK, MessageBoxImage.Error);
        }
    }

    private static int? GetDurationSeconds(IEnumerable<string> args)
    {
        const string prefix = "--duration-seconds=";

        var option = args.FirstOrDefault(arg => arg.StartsWith(prefix, StringComparison.OrdinalIgnoreCase));
        if (option is null)
        {
            return null;
        }

        if (!int.TryParse(option[prefix.Length..], out var seconds) || seconds is < 1 or > 600)
        {
            throw new InvalidOperationException("Duration must be between 1 and 600 seconds.");
        }

        return seconds;
    }

    private static string GetDefaultPicturesFolder()
    {
        var picturesFolder = Environment.GetFolderPath(Environment.SpecialFolder.MyPictures);
        if (string.IsNullOrWhiteSpace(picturesFolder))
        {
            throw new InvalidOperationException("Windows did not provide a Pictures folder for this user.");
        }

        return Path.GetFullPath(picturesFolder);
    }

    private static string? GetPhotosFolderOverride(IEnumerable<string> args)
    {
        const string prefix = "--photos-folder=";
        var option = args.FirstOrDefault(arg => arg.StartsWith(prefix, StringComparison.OrdinalIgnoreCase));
        if (option is null)
        {
            return null;
        }

        var path = option[prefix.Length..].Trim();
        if (string.IsNullOrWhiteSpace(path))
        {
            throw new InvalidOperationException("The --photos-folder option requires a folder path.");
        }

        return Path.GetFullPath(path);
    }

    private static SettingsStore LoadOrCreateSettings(string initialPhotosFolder)
    {
        var localApplicationData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        if (string.IsNullOrWhiteSpace(localApplicationData))
        {
            throw new InvalidOperationException("Windows did not provide a local application-data folder.");
        }

        var settingsStore = new SettingsStore(
            Path.Combine(localApplicationData, "TotallyTiles", "settings.json"));
        if (!File.Exists(settingsStore.FilePath))
        {
            var collectionName = Path.GetFileName(initialPhotosFolder.TrimEnd(
                Path.DirectorySeparatorChar,
                Path.AltDirectorySeparatorChar));
            if (string.IsNullOrWhiteSpace(collectionName))
            {
                collectionName = "Pictures";
            }

            var collection = new PhotoCollection(Guid.NewGuid(), collectionName, initialPhotosFolder);
            settingsStore.Update(PersistedSettings.Default with
            {
                Collections = [collection],
                ActiveCollectionId = collection.Id
            });
            settingsStore.Save();
        }

        return settingsStore;
    }

    private void StartVintagePrintsSlideshow(List<ImageAsset> photoAssets, double sceneDurationSeconds)
    {
        slideshowTimer = new DispatcherTimer(
            TimeSpan.FromSeconds(sceneDurationSeconds),
            DispatcherPriority.Background,
            (_, _) =>
            {
                try
                {
                    var scene = LoadNextVintageScene(photoAssets);
                    var host = surfaceHost
                        ?? throw new InvalidOperationException("The desktop surface host is not running.");
                    host.BeginCrossfade(CreateRenderer(scene));
                    StartCrossfadeAnimation(host);
                }
                catch (Exception exception) when (
                    exception is InvalidOperationException or
                    IOException or
                    UnauthorizedAccessException or
                    ArgumentException or
                    NotSupportedException or
                    System.ComponentModel.Win32Exception)
                {
                    slideshowTimer?.Stop();
                    ReportFailure(exception, showDialog: true);
                    Shutdown(-1);
                }
            },
            Dispatcher);
        slideshowTimer.Start();
    }

    private void StartCrossfadeAnimation(NativeDesktopSurfaceHost host)
    {
        crossfadeTimer?.Stop();
        crossfadeStopwatch?.Stop();
        crossfadeStopwatch = Stopwatch.StartNew();
        crossfadeTimer = new DispatcherTimer(
            TimeSpan.FromMilliseconds(33),
            DispatcherPriority.Render,
            (_, _) =>
            {
                try
                {
                    var stopwatch = crossfadeStopwatch
                        ?? throw new InvalidOperationException("The crossfade timer has no active clock.");
                    var progress = Math.Min(
                        1,
                        stopwatch.Elapsed.TotalSeconds / SceneCrossfadeDurationSeconds);
                    host.SetCrossfadeProgress(progress);
                    if (progress >= 1)
                    {
                        crossfadeTimer?.Stop();
                        stopwatch.Stop();
                    }
                }
                catch (Exception exception) when (
                    exception is InvalidOperationException or
                    IOException or
                    UnauthorizedAccessException or
                    ArgumentException or
                    NotSupportedException or
                    System.ComponentModel.Win32Exception)
                {
                    crossfadeTimer?.Stop();
                    ReportFailure(exception, showDialog: true);
                    Shutdown(-1);
                }
            },
            Dispatcher);
        crossfadeTimer.Start();
    }

    private static DecodedVintagePrintsScene LoadNextVintageScene(List<ImageAsset> photoAssets)
    {
        while (photoAssets.Count >= 2)
        {
            var scene = VintagePrintsSceneComposer.MakeScene(photoAssets);
            var decodedImages = new List<BitmapSource>(scene.AssetPaths.Count);
            try
            {
                foreach (var imagePath in scene.AssetPaths)
                {
                    decodedImages.Add(WpfVintagePrintsRenderer.DecodeImage(imagePath));
                }

                return new DecodedVintagePrintsScene(scene, decodedImages.AsReadOnly());
            }
            catch (PhotoDecodeException exception)
            {
                photoAssets.RemoveAll(asset =>
                    string.Equals(asset.Path, exception.ImagePath, StringComparison.OrdinalIgnoreCase));
                WriteDiagnostic(exception.ToString());
            }
        }

        throw new InvalidOperationException(
            "Fewer than two readable photos remain in the active collection. " +
            "Check the wallpaper host log for image decoder errors.");
    }

    private static Func<int, int, WpfSurfaceBitmap> CreateRenderer(DecodedVintagePrintsScene scene) =>
        (width, height) => WpfVintagePrintsRenderer.Render(width, height, scene.Scene, scene.Images);

    private static void VerifyVintagePrintsRenderer()
    {
        VerifyDecodedAspectRatio();
        VerifyCrossfadeBlend();

        var scene = new VintagePrintsScene(
            [
                new PrintPlacement(0.32, 0.5, 0.42, 0, IsFocal: false),
                new PrintPlacement(0.68, 0.5, 0.42, 0, IsFocal: true)
            ],
            ["background", "focal"]);
        var pixels = new byte[] { 30, 70, 220, 255 };
        var sampleImage = BitmapSource.Create(1, 1, 96, 96, PixelFormats.Bgra32, null, pixels, 4);
        sampleImage.Freeze();

        using var rendered = WpfVintagePrintsRenderer.Render(128, 128, scene, [sampleImage, sampleImage]);
        var background = ReadPixel(rendered, 41, 64);
        var focal = ReadPixel(rendered, 87, 64);
        var border = ReadPixel(rendered, 15, 64);
        if (background.R != background.G || background.G != background.B ||
            focal.R <= focal.G || focal.G <= focal.B ||
            border.R < 245 || border.G < 245 || border.B < 245)
        {
            throw new InvalidOperationException(
                $"Vintage Prints render verification failed: background {background}, focal {focal}, border {border}.");
        }

        File.WriteAllText(
            Path.Combine(Path.GetTempPath(), "TotallyTilesWallpaperHostSpike-vintage-prints-validation.txt"),
            $"Background print (grayscale): {background}{Environment.NewLine}" +
            $"Focal print (color): {focal}{Environment.NewLine}" +
            $"Paper border: {border}{Environment.NewLine}" +
            "Crossfade midpoint: verified at 50% blend" + Environment.NewLine);
    }

    private static void VerifyCrossfadeBlend()
    {
        using var outgoing = new WpfSurfaceBitmap(1, 1, [0, 0, 0, 255]);
        using var incoming = new WpfSurfaceBitmap(1, 1, [255, 255, 255, 255]);
        using var midpoint = WpfSurfaceBitmap.Blend(outgoing, incoming, 0.5);
        if (midpoint.Pixels[0] is < 127 or > 128 ||
            midpoint.Pixels[1] is < 127 or > 128 ||
            midpoint.Pixels[2] is < 127 or > 128 ||
            midpoint.Pixels[3] != 255)
        {
            throw new InvalidOperationException("Crossfade blending did not produce the expected midpoint.");
        }
    }

    private static void VerifyDecodedAspectRatio()
    {
        const int sourceWidth = 3200;
        const int sourceHeight = 1200;
        var path = Path.Combine(Path.GetTempPath(), $"TotallyTiles-aspect-{Guid.NewGuid():N}.jpg");
        var source = BitmapSource.Create(
            sourceWidth,
            sourceHeight,
            96,
            96,
            PixelFormats.Bgr32,
            null,
            new byte[checked(sourceWidth * sourceHeight * 4)],
            sourceWidth * 4);
        try
        {
            var encoder = new JpegBitmapEncoder { QualityLevel = 85 };
            encoder.Frames.Add(BitmapFrame.Create(source));
            using (var stream = File.Create(path))
            {
                encoder.Save(stream);
            }

            var decoded = WpfVintagePrintsRenderer.DecodeImage(path);
            var sourceAspectRatio = sourceWidth / (double)sourceHeight;
            var decodedAspectRatio = decoded.PixelWidth / (double)decoded.PixelHeight;
            if (Math.Abs(sourceAspectRatio - decodedAspectRatio) > 0.01)
            {
                throw new InvalidOperationException(
                    $"Photo decode changed the aspect ratio from {sourceAspectRatio:0.###} to {decodedAspectRatio:0.###}.");
            }
        }
        finally
        {
            if (File.Exists(path))
            {
                File.Delete(path);
            }
        }
    }

    private static Color ReadPixel(WpfSurfaceBitmap bitmap, int x, int y)
    {
        var offset = checked((y * bitmap.Width + x) * 4);
        return Color.FromArgb(
            bitmap.Pixels[offset + 3],
            bitmap.Pixels[offset + 2],
            bitmap.Pixels[offset + 1],
            bitmap.Pixels[offset]);
    }

    private static void WriteDiagnostic(string message)
    {
        var logPath = Path.Combine(Path.GetTempPath(), "TotallyTilesWallpaperHostSpike.log");
        File.AppendAllText(logPath, $"{DateTimeOffset.Now:O}{Environment.NewLine}{message}{Environment.NewLine}");
    }

    private void StartShutdownTimer(IEnumerable<string> args, int? durationSeconds = null)
    {
        var duration = durationSeconds ?? GetDurationSeconds(args);
        if (duration is null)
        {
            return;
        }

        shutdownTimer = new DispatcherTimer(
            TimeSpan.FromSeconds(duration.Value),
            DispatcherPriority.Normal,
            (_, _) =>
            {
                shutdownTimer?.Stop();
                Shutdown();
            },
            Dispatcher);
        shutdownTimer.Start();
    }

    private sealed record DecodedVintagePrintsScene(
        VintagePrintsScene Scene,
        IReadOnlyList<BitmapSource> Images);
}
