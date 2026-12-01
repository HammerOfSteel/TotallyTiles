using TotallyTiles.Engine.Content;
using TotallyTiles.Engine.VintagePrints;

namespace TotallyTiles.Engine.Tests.VintagePrints;

public sealed class VintagePrintsSceneComposerTests
{
    [Fact]
    public void SceneIsEmptyWhenThereAreFewerThanTwoAssets()
    {
        Assert.Empty(VintagePrintsSceneComposer.MakeScene([], new Random(1)).Prints);
        Assert.Empty(VintagePrintsSceneComposer.MakeScene([Asset(0)], new Random(1)).Prints);
    }

    [Fact]
    public void SceneHasDistinctAssetsAndExactlyOneFocalPrintLast()
    {
        var scene = VintagePrintsSceneComposer.MakeScene(Assets(20), new Random(11));

        Assert.Equal(scene.Prints.Count, scene.AssetPaths.Count);
        Assert.Equal(scene.AssetPaths.Count, scene.AssetPaths.Distinct(StringComparer.OrdinalIgnoreCase).Count());
        Assert.True(scene.Prints[^1].IsFocal);
        Assert.DoesNotContain(scene.Prints.SkipLast(1), placement => placement.IsFocal);
        Assert.InRange(scene.Prints.Count - 1, 10, 16);
    }

    [Fact]
    public void SceneCapsBackgroundCountToLeaveOneFocalAsset()
    {
        var scene = VintagePrintsSceneComposer.MakeScene(Assets(3), new Random(2));

        Assert.Equal(3, scene.Prints.Count);
        Assert.Equal(3, scene.AssetPaths.Count);
    }

    [Fact]
    public void PlacementsAndMotionStayWithinConfiguredRanges()
    {
        var scene = VintagePrintsSceneComposer.MakeScene(Assets(20), new Random(3));
        var backgrounds = scene.Prints.SkipLast(1);
        foreach (var placement in backgrounds)
        {
            Assert.InRange(placement.CenterXFraction, -0.08, 1.08);
            Assert.InRange(placement.CenterYFraction, -0.08, 1.08);
            Assert.InRange(placement.WidthFraction, 0.22, 0.34);
            Assert.InRange(placement.RotationDegrees, -15, 15);
        }

        var focal = scene.Prints[^1];
        Assert.InRange(focal.CenterXFraction, 0.35, 0.65);
        Assert.InRange(focal.CenterYFraction, 0.35, 0.65);
        Assert.InRange(focal.WidthFraction, 0.34, 0.48);
        Assert.InRange(focal.RotationDegrees, -6, 6);

        var focalMotion = VintagePrintsSceneComposer.RandomFocalMotion(new Random(4));
        Assert.InRange(focalMotion.EndScale, 1.04, 1.12);
        Assert.InRange(focalMotion.RotationDriftDegrees, -4, 4);
    }

    [Fact]
    public void CameraMotionZoomsInOrOutWithSmallRotationDrift()
    {
        var random = new Random(5);
        var sawZoomIn = false;
        var sawZoomOut = false;
        for (var index = 0; index < 200; index++)
        {
            var motion = VintagePrintsSceneComposer.RandomCameraMotion(random);
            Assert.Equal(0, motion.StartRotationDegrees);
            Assert.InRange(motion.EndRotationDegrees, -3, 3);
            if (motion.StartScale == 1.0)
            {
                sawZoomIn = true;
                Assert.InRange(motion.EndScale, 1.06, 1.16);
            }
            else
            {
                sawZoomOut = true;
                Assert.InRange(motion.StartScale, 1.06, 1.16);
                Assert.Equal(1.0, motion.EndScale);
            }
        }

        Assert.True(sawZoomIn);
        Assert.True(sawZoomOut);
    }

    private static ImageAsset[] Assets(int count) =>
        Enumerable.Range(0, count)
            .Select(index => new ImageAsset(index.ToString(), Path.GetFullPath($"{index}.jpg")))
            .ToArray();

    private static ImageAsset Asset(int id) =>
        new(id.ToString(), Path.GetFullPath($"{id}.jpg"));
}
