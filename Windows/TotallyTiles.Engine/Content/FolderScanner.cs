namespace TotallyTiles.Engine.Content;

public static class FolderScanner
{
    private static readonly HashSet<string> SupportedExtensions = new(StringComparer.OrdinalIgnoreCase)
    {
        ".jpg",
        ".jpeg",
        ".png",
        ".heic",
        ".gif",
        ".webp"
    };

    public static IReadOnlyList<ImageAsset> Scan(string rootPath)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(rootPath);
        var fullRootPath = Path.GetFullPath(rootPath);
        if (!Directory.Exists(fullRootPath))
        {
            throw new DirectoryNotFoundException($"Collection folder does not exist: {fullRootPath}");
        }

        var options = new EnumerationOptions
        {
            RecurseSubdirectories = true,
            IgnoreInaccessible = false,
            AttributesToSkip = FileAttributes.Hidden | FileAttributes.System,
            ReturnSpecialDirectories = false
        };
        var assets = Directory.EnumerateFiles(fullRootPath, "*", options)
            .Where(filePath => SupportedExtensions.Contains(Path.GetExtension(filePath)))
            .Select(filePath =>
            {
                var fullPath = Path.GetFullPath(filePath);
                return new ImageAsset(fullPath, fullPath);
            })
            .OrderBy(asset => asset.Path, StringComparer.OrdinalIgnoreCase)
            .ToArray();

        return Array.AsReadOnly(assets);
    }
}
