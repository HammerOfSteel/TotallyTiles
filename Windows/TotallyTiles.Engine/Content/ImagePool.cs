namespace TotallyTiles.Engine.Content;

public sealed class ImagePool
{
    private static readonly StringComparer PathComparer = StringComparer.OrdinalIgnoreCase;
    private readonly object sync = new();
    private readonly List<ImageAsset> assets;

    public ImagePool(IEnumerable<ImageAsset>? assets = null)
    {
        this.assets = [];
        if (assets is not null)
        {
            foreach (var asset in assets)
            {
                Add(asset);
            }
        }
    }

    public IReadOnlyList<ImageAsset> Assets
    {
        get
        {
            lock (sync)
            {
                return Array.AsReadOnly(assets.ToArray());
            }
        }
    }

    public bool IsEmpty
    {
        get
        {
            lock (sync)
            {
                return assets.Count == 0;
            }
        }
    }

    public void Add(ImageAsset asset)
    {
        ArgumentNullException.ThrowIfNull(asset);
        var normalizedAsset = asset with { Path = Path.GetFullPath(asset.Path) };
        lock (sync)
        {
            if (!assets.Any(existing => PathComparer.Equals(existing.Path, normalizedAsset.Path)))
            {
                assets.Add(normalizedAsset);
            }
        }
    }

    public void Remove(string path)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(path);
        var normalizedPath = Path.GetFullPath(path);
        lock (sync)
        {
            assets.RemoveAll(asset => PathComparer.Equals(asset.Path, normalizedPath));
        }
    }

    public ImageAsset? RandomAsset(string? excludingPath = null, Random? random = null)
    {
        lock (sync)
        {
            if (assets.Count == 0)
            {
                return null;
            }

            var normalizedExcludingPath = string.IsNullOrWhiteSpace(excludingPath)
                ? null
                : Path.GetFullPath(excludingPath);
            var candidates = normalizedExcludingPath is null
                ? assets
                : assets.Where(asset => !PathComparer.Equals(asset.Path, normalizedExcludingPath)).ToList();
            if (candidates.Count == 0)
            {
                candidates = assets;
            }

            var source = random ?? Random.Shared;
            return candidates[source.Next(candidates.Count)];
        }
    }

    public void ReplaceAll(IEnumerable<ImageAsset> replacement)
    {
        ArgumentNullException.ThrowIfNull(replacement);
        var replacementAssets = replacement
            .Select(asset => asset with { Path = Path.GetFullPath(asset.Path) })
            .ToArray();
        lock (sync)
        {
            assets.Clear();
            foreach (var asset in replacementAssets)
            {
                if (!assets.Any(existing => PathComparer.Equals(existing.Path, asset.Path)))
                {
                    assets.Add(asset);
                }
            }
        }
    }
}
