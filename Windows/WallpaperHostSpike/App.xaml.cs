using System.IO;
using System.Windows;
using System.Windows.Threading;

namespace WallpaperHostSpike;

public partial class App : Application
{
    private DispatcherTimer? shutdownTimer;
    private NativeDesktopSurfaceHost? surfaceHost;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        ShutdownMode = ShutdownMode.OnExplicitShutdown;
        var inspectHidden = e.Args.Contains("--inspect-hidden", StringComparer.OrdinalIgnoreCase);

        try
        {
            var desktopHost = DesktopSurfaceHost.DiscoverDesktopHost();
            var monitors = DesktopSurfaceHost.GetMonitorBounds();
            if (monitors.Count == 0)
            {
                throw new InvalidOperationException("Windows did not report any active monitors.");
            }
            if (inspectHidden)
            {
                surfaceHost = new NativeDesktopSurfaceHost(desktopHost, monitors, inspectionMode: true);
                surfaceHost.Start();
                Shutdown();
                return;
            }

            var durationSeconds = GetDurationSeconds(e.Args);
            surfaceHost = new NativeDesktopSurfaceHost(desktopHost, monitors, inspectionMode: false);
            surfaceHost.Start();
            shutdownTimer = new DispatcherTimer(TimeSpan.FromSeconds(durationSeconds), DispatcherPriority.Normal, (_, _) =>
            {
                shutdownTimer?.Stop();
                Shutdown();
            }, Dispatcher);
            shutdownTimer.Start();
        }
        catch (InvalidOperationException ex)
        {
            surfaceHost?.Dispose();
            ReportFailure(ex, !inspectHidden);
            Shutdown(-1);
        }
        catch (System.ComponentModel.Win32Exception ex)
        {
            surfaceHost?.Dispose();
            ReportFailure(ex, !inspectHidden);
            Shutdown(-1);
        }
    }

    protected override void OnExit(ExitEventArgs e)
    {
        shutdownTimer?.Stop();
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
            MessageBox.Show(exception.Message, "Wallpaper host spike failed", MessageBoxButton.OK, MessageBoxImage.Error);
        }
    }

    private static int GetDurationSeconds(IEnumerable<string> args)
    {
        const int defaultDurationSeconds = 90;
        const string prefix = "--duration-seconds=";

        var option = args.FirstOrDefault(arg => arg.StartsWith(prefix, StringComparison.OrdinalIgnoreCase));
        if (option is null)
        {
            return defaultDurationSeconds;
        }

        if (!int.TryParse(option[prefix.Length..], out var seconds) || seconds is < 1 or > 600)
        {
            throw new InvalidOperationException("Duration must be between 1 and 600 seconds.");
        }

        return seconds;
    }
}
