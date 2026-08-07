// Sources/WallpaperEngineKit/Content/FolderScanner.swift
import Foundation

/// Recursively scans a collection's root folder for supported image types.
public enum FolderScanner {
    public static let supportedExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "gif", "webp"]

    public static func scan(rootURL: URL) -> [ImageAsset] {
        guard let enumerator = FileManager.default.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var assets: [ImageAsset] = []
        for case let fileURL as URL in enumerator {
            guard let resourceValues = try? fileURL.resourceValues(forKeys: [.isRegularFileKey]),
                  resourceValues.isRegularFile == true else { continue }
            guard supportedExtensions.contains(fileURL.pathExtension.lowercased()) else { continue }
            assets.append(ImageAsset(id: fileURL.path, url: fileURL))
        }
        return assets
    }
}
