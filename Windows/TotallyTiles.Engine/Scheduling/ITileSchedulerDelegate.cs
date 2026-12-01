using TotallyTiles.Engine.Content;

namespace TotallyTiles.Engine.Scheduling;

public interface ITileSchedulerDelegate
{
    void Preload(string tileId, ImageAsset asset, Action<bool> completion);

    void SwapTo(string tileId, ImageAsset asset);
}
