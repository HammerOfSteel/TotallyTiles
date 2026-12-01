using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using TotallyTiles.Engine.VintagePrints;

namespace WallpaperHostSpike;

internal sealed class PhotoDecodeException(string imagePath, Exception innerException)
    : Exception($"Could not decode photo '{imagePath}'.", innerException)
{
    public string ImagePath { get; } = imagePath;
}

internal static class WpfVintagePrintsRenderer
{
    private const double PrintBorderInsetFraction = 0.06;
    private const int MaximumDecodedImageDimension = 1600;

    private static readonly Brush Background = Freeze(new SolidColorBrush(Color.FromRgb(18, 19, 22)));
    private static readonly Brush White = Freeze(new SolidColorBrush(Colors.White));
    private static readonly Brush Shadow = Freeze(new SolidColorBrush(Color.FromArgb(22, 0, 0, 0)));

    public static BitmapSource DecodeImage(string imagePath)
    {
        try
        {
            var sourceSize = ReadSourceSize(imagePath);
            var scale = Math.Min(
                1.0,
                MaximumDecodedImageDimension / (double)Math.Max(sourceSize.Width, sourceSize.Height));
            var decodeWidth = Math.Max(1, (int)Math.Round(sourceSize.Width * scale));
            using var stream = new FileStream(
                imagePath,
                FileMode.Open,
                FileAccess.Read,
                FileShare.ReadWrite | FileShare.Delete);
            var bitmap = new BitmapImage();
            bitmap.BeginInit();
            bitmap.CacheOption = BitmapCacheOption.OnLoad;
            bitmap.CreateOptions = BitmapCreateOptions.IgnoreColorProfile;
            bitmap.DecodePixelWidth = decodeWidth;
            bitmap.StreamSource = stream;
            bitmap.EndInit();
            bitmap.Freeze();
            return bitmap;
        }
        catch (Exception exception) when (
            exception is IOException or
            UnauthorizedAccessException or
            NotSupportedException or
            FormatException or
            ArgumentException or
            COMException)
        {
            throw new PhotoDecodeException(imagePath, exception);
        }
    }

    private static (int Width, int Height) ReadSourceSize(string imagePath)
    {
        using var stream = new FileStream(
            imagePath,
            FileMode.Open,
            FileAccess.Read,
            FileShare.ReadWrite | FileShare.Delete);
        var decoder = BitmapDecoder.Create(
            stream,
            BitmapCreateOptions.PreservePixelFormat,
            BitmapCacheOption.OnDemand);
        if (decoder.Frames.Count == 0)
        {
            throw new InvalidDataException("The image decoder returned no frames.");
        }

        var frame = decoder.Frames[0];
        if (frame.PixelWidth <= 0 || frame.PixelHeight <= 0)
        {
            throw new InvalidDataException("The image decoder returned invalid dimensions.");
        }

        return (frame.PixelWidth, frame.PixelHeight);
    }

    public static WpfSurfaceBitmap Render(
        int width,
        int height,
        VintagePrintsScene scene,
        IReadOnlyList<BitmapSource> images)
    {
        ArgumentNullException.ThrowIfNull(scene);
        ArgumentNullException.ThrowIfNull(images);
        if (width <= 0 || height <= 0)
        {
            throw new ArgumentOutOfRangeException(nameof(width), "Render dimensions must be positive.");
        }

        if (scene.Prints.Count == 0 || scene.Prints.Count != images.Count)
        {
            throw new ArgumentException("The scene must contain one decoded image for each print.", nameof(scene));
        }

        var grayscaleImages = images
            .Select(image =>
            {
                var grayscale = new FormatConvertedBitmap(image, PixelFormats.Gray8, null, 0);
                grayscale.Freeze();
                return grayscale;
            })
            .ToArray();

        var visual = new DrawingVisual();
        using (var context = visual.RenderOpen())
        {
            var bounds = new Rect(0, 0, width, height);
            context.DrawRectangle(Background, null, bounds);

            for (var index = 0; index < scene.Prints.Count; index++)
            {
                var placement = scene.Prints[index];
                var image = images[index];
                if (image.PixelWidth <= 0 || image.PixelHeight <= 0)
                {
                    throw new InvalidDataException("A decoded photo has invalid dimensions.");
                }

                var printWidth = width * placement.WidthFraction;
                var printHeight = printWidth * image.PixelHeight / image.PixelWidth;
                var centerX = width * placement.CenterXFraction;
                var centerY = height * placement.CenterYFraction;
                var printBounds = new Rect(
                    centerX - printWidth / 2,
                    centerY - printHeight / 2,
                    printWidth,
                    printHeight);
                var inset = Math.Min(printWidth, printHeight) * PrintBorderInsetFraction;
                var photoBounds = printBounds;
                photoBounds.Inflate(-inset, -inset);

                context.PushTransform(new RotateTransform(placement.RotationDegrees, centerX, centerY));
                context.DrawRectangle(Shadow, null, new Rect(
                    printBounds.X + 4,
                    printBounds.Y + 6,
                    printBounds.Width,
                    printBounds.Height));
                context.DrawRectangle(White, null, printBounds);
                context.PushClip(new RectangleGeometry(photoBounds));
                var photo = placement.IsFocal ? image : grayscaleImages[index];
                context.DrawImage(photo, CoverBounds(photo, photoBounds));
                context.Pop();
                context.Pop();
            }
        }

        var bitmap = new RenderTargetBitmap(width, height, 96, 96, PixelFormats.Pbgra32);
        bitmap.Render(visual);
        var pixels = new byte[checked(width * height * 4)];
        bitmap.CopyPixels(pixels, width * 4, 0);
        return new WpfSurfaceBitmap(width, height, pixels);
    }

    private static Rect CoverBounds(BitmapSource image, Rect destination)
    {
        var scale = Math.Max(
            destination.Width / image.PixelWidth,
            destination.Height / image.PixelHeight);
        var drawWidth = image.PixelWidth * scale;
        var drawHeight = image.PixelHeight * scale;
        return new Rect(
            destination.X + (destination.Width - drawWidth) / 2,
            destination.Y + (destination.Height - drawHeight) / 2,
            drawWidth,
            drawHeight);
    }

    private static Brush Freeze(SolidColorBrush brush)
    {
        brush.Freeze();
        return brush;
    }
}
