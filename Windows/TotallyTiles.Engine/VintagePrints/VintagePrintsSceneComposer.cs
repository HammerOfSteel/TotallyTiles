using TotallyTiles.Engine.Content;

namespace TotallyTiles.Engine.VintagePrints;

public readonly record struct FocalMotionKeyframe(double EndScale, double RotationDriftDegrees);

public readonly record struct SceneCameraMotion(
    double StartScale,
    double EndScale,
    double StartRotationDegrees,
    double EndRotationDegrees);

public static class VintagePrintsSceneComposer
{
    public const int BackgroundCountMin = 10;
    public const int BackgroundCountMax = 16;
    public const double BackgroundCenterMin = -0.08;
    public const double BackgroundCenterMax = 1.08;
    public const double BackgroundWidthMin = 0.22;
    public const double BackgroundWidthMax = 0.34;
    public const double BackgroundRotationMinDegrees = -15;
    public const double BackgroundRotationMaxDegrees = 15;
    public const double FocalCenterMin = 0.35;
    public const double FocalCenterMax = 0.65;
    public const double FocalWidthMin = 0.34;
    public const double FocalWidthMax = 0.48;
    public const double FocalRotationMinDegrees = -6;
    public const double FocalRotationMaxDegrees = 6;
    public const double FocalEndScaleMin = 1.04;
    public const double FocalEndScaleMax = 1.12;
    public const double FocalRotationDriftMinDegrees = -4;
    public const double FocalRotationDriftMaxDegrees = 4;
    public const double CameraZoomedScaleMin = 1.06;
    public const double CameraZoomedScaleMax = 1.16;
    public const double CameraRotationDriftMinDegrees = -3;
    public const double CameraRotationDriftMaxDegrees = 3;

    public static VintagePrintsScene MakeScene(
        IReadOnlyList<ImageAsset> assetPool,
        Random? random = null)
    {
        ArgumentNullException.ThrowIfNull(assetPool);
        if (assetPool.Count < 2)
        {
            return new VintagePrintsScene([], []);
        }

        var source = random ?? Random.Shared;
        var shuffled = assetPool.ToList();
        Shuffle(shuffled, source);
        var backgroundCount = Math.Min(source.Next(BackgroundCountMin, BackgroundCountMax + 1), shuffled.Count - 1);
        var backgroundAssets = shuffled.Take(backgroundCount).ToArray();
        var focalAsset = shuffled[backgroundCount];
        var placements = new List<PrintPlacement>(backgroundCount + 1);

        for (var index = 0; index < backgroundCount; index++)
        {
            placements.Add(new PrintPlacement(
                NextDouble(source, BackgroundCenterMin, BackgroundCenterMax),
                NextDouble(source, BackgroundCenterMin, BackgroundCenterMax),
                NextDouble(source, BackgroundWidthMin, BackgroundWidthMax),
                NextDouble(source, BackgroundRotationMinDegrees, BackgroundRotationMaxDegrees),
                IsFocal: false));
        }

        placements.Add(new PrintPlacement(
            NextDouble(source, FocalCenterMin, FocalCenterMax),
            NextDouble(source, FocalCenterMin, FocalCenterMax),
            NextDouble(source, FocalWidthMin, FocalWidthMax),
            NextDouble(source, FocalRotationMinDegrees, FocalRotationMaxDegrees),
            IsFocal: true));

        var assetPaths = backgroundAssets
            .Select(asset => asset.Path)
            .Append(focalAsset.Path)
            .ToArray();
        return new VintagePrintsScene(
            Array.AsReadOnly(placements.ToArray()),
            Array.AsReadOnly(assetPaths));
    }

    public static FocalMotionKeyframe RandomFocalMotion(Random? random = null)
    {
        var source = random ?? Random.Shared;
        return new FocalMotionKeyframe(
            NextDouble(source, FocalEndScaleMin, FocalEndScaleMax),
            NextDouble(source, FocalRotationDriftMinDegrees, FocalRotationDriftMaxDegrees));
    }

    public static SceneCameraMotion RandomCameraMotion(Random? random = null)
    {
        var source = random ?? Random.Shared;
        var zoomedScale = NextDouble(source, CameraZoomedScaleMin, CameraZoomedScaleMax);
        var zoomingIn = source.Next(2) == 0;
        var rotationDrift = NextDouble(source, CameraRotationDriftMinDegrees, CameraRotationDriftMaxDegrees);
        return new SceneCameraMotion(
            StartScale: zoomingIn ? 1.0 : zoomedScale,
            EndScale: zoomingIn ? zoomedScale : 1.0,
            StartRotationDegrees: 0,
            EndRotationDegrees: rotationDrift);
    }

    private static double NextDouble(Random random, double minimum, double maximum) =>
        minimum + random.NextDouble() * (maximum - minimum);

    private static void Shuffle<T>(IList<T> items, Random random)
    {
        for (var index = items.Count - 1; index > 0; index--)
        {
            var swapIndex = random.Next(index + 1);
            (items[index], items[swapIndex]) = (items[swapIndex], items[index]);
        }
    }
}
