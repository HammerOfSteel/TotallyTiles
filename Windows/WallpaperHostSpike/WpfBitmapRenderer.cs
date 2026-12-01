using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace WallpaperHostSpike;

internal sealed class WpfSurfaceBitmap : IDisposable
{
    private readonly GCHandle pinnedPixels;

    public WpfSurfaceBitmap(int width, int height, byte[] pixels)
    {
        Width = width;
        Height = height;
        Pixels = pixels;
        pinnedPixels = GCHandle.Alloc(Pixels, GCHandleType.Pinned);
        BitmapInfo = new NativeBitmapInfo
        {
            Header = new NativeBitmapInfoHeader
            {
                Size = (uint)Marshal.SizeOf<NativeBitmapInfoHeader>(),
                Width = width,
                Height = -height,
                Planes = 1,
                BitCount = 32,
                Compression = 0,
                SizeImage = (uint)pixels.Length
            }
        };
    }

    public int Width { get; }

    public int Height { get; }

    public byte[] Pixels { get; }

    public IntPtr PixelAddress => pinnedPixels.AddrOfPinnedObject();

    public NativeBitmapInfo BitmapInfo { get; }

    public int LastBlitResult { get; set; }

    public static WpfSurfaceBitmap Blend(WpfSurfaceBitmap from, WpfSurfaceBitmap to, double progress)
    {
        ArgumentNullException.ThrowIfNull(from);
        ArgumentNullException.ThrowIfNull(to);
        var pixels = new byte[from.Pixels.Length];
        BlendInto(from, to, progress, pixels);
        return new WpfSurfaceBitmap(from.Width, from.Height, pixels);
    }

    public static void BlendInto(
        WpfSurfaceBitmap from,
        WpfSurfaceBitmap to,
        double progress,
        byte[] destination)
    {
        ArgumentNullException.ThrowIfNull(from);
        ArgumentNullException.ThrowIfNull(to);
        ArgumentNullException.ThrowIfNull(destination);
        if (from.Width != to.Width || from.Height != to.Height ||
            from.Pixels.Length != to.Pixels.Length ||
            destination.Length != from.Pixels.Length)
        {
            throw new ArgumentException("Crossfade buffers must have matching dimensions.");
        }

        if (!double.IsFinite(progress) || progress is < 0 or > 1)
        {
            throw new ArgumentOutOfRangeException(nameof(progress), "Crossfade progress must be between zero and one.");
        }

        var targetWeight = (int)Math.Round(progress * byte.MaxValue);
        var sourceWeight = byte.MaxValue - targetWeight;
        Parallel.For(0, from.Height, row =>
        {
            var start = row * from.Width * 4;
            var end = start + from.Width * 4;
            for (var index = start; index < end; index++)
            {
                destination[index] = (byte)(
                    (from.Pixels[index] * sourceWeight +
                     to.Pixels[index] * targetWeight +
                     byte.MaxValue / 2) / byte.MaxValue);
            }
        });
    }

    public void Dispose()
    {
        if (pinnedPixels.IsAllocated)
        {
            pinnedPixels.Free();
        }
    }
}

[StructLayout(LayoutKind.Sequential)]
internal struct NativeBitmapInfoHeader
{
    public uint Size;
    public int Width;
    public int Height;
    public ushort Planes;
    public ushort BitCount;
    public uint Compression;
    public uint SizeImage;
    public int XPixelsPerMeter;
    public int YPixelsPerMeter;
    public uint ColorsUsed;
    public uint ColorsImportant;
}

[StructLayout(LayoutKind.Sequential)]
internal struct NativeBitmapInfo
{
    public NativeBitmapInfoHeader Header;
}

internal static class WpfBitmapRenderer
{
    public const uint BackgroundColorRef = 0x002E2218;

    private static readonly Brush Background = new SolidColorBrush(Color.FromRgb(24, 34, 46));
    private static readonly Brush[] TileBrushes =
    [
        new SolidColorBrush(Color.FromRgb(59, 102, 127)),
        new SolidColorBrush(Color.FromRgb(107, 125, 91)),
        new SolidColorBrush(Color.FromRgb(143, 92, 75)),
        new SolidColorBrush(Color.FromRgb(91, 83, 128))
    ];

    public static WpfSurfaceBitmap Render(int width, int height)
    {
        if (width <= 0 || height <= 0)
        {
            throw new ArgumentOutOfRangeException(nameof(width), "Render dimensions must be positive.");
        }

        var visual = new DrawingVisual();
        using (var context = visual.RenderOpen())
        {
            var bounds = new Rect(0, 0, width, height);
            context.DrawRectangle(Background, null, bounds);

            var tileWidth = bounds.Width * 0.22;
            var tileHeight = bounds.Height * 0.38;
            var tileBounds =
                new[]
                {
                    new Rect(bounds.Width * 0.12, bounds.Height * 0.18, tileWidth, tileHeight),
                    new Rect(bounds.Width * 0.40, bounds.Height * 0.10, tileWidth * 1.4, tileHeight * 0.8),
                    new Rect(bounds.Width * 0.68, bounds.Height * 0.23, tileWidth, tileHeight * 1.2),
                    new Rect(bounds.Width * 0.30, bounds.Height * 0.57, tileWidth * 1.6, tileHeight * 0.75)
                };
            for (var index = 0; index < tileBounds.Length; index++)
            {
                context.DrawRoundedRectangle(TileBrushes[index], null, tileBounds[index], 8, 8);
            }
        }

        var bitmap = new RenderTargetBitmap(width, height, 96, 96, PixelFormats.Pbgra32);
        bitmap.Render(visual);
        var pixels = new byte[checked(width * height * 4)];
        bitmap.CopyPixels(pixels, width * 4, 0);
        return new WpfSurfaceBitmap(width, height, pixels);
    }
}
