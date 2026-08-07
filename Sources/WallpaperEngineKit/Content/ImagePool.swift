// Sources/WallpaperEngineKit/Content/ImagePool.swift
import Foundation

/// A single image file discovered in an active collection's folder(s).
public struct ImageAsset: Identifiable, Equatable {
    public let id: String
    public let url: URL

    public init(id: String, url: URL) {
        self.id = id
        self.url = url
    }
}

/// The live set of images available for tiles to draw from. Updated by
/// FolderScanner (initial scan) and FolderWatching (live add/remove events).
/// Not thread-safe by design: callers must serialize access on a single
/// queue (the engine's dedicated content queue), matching AppKit's
/// single-writer usage pattern for this kind of mutable state.
public final class ImagePool {
    public private(set) var assets: [ImageAsset]

    public init(assets: [ImageAsset] = []) {
        self.assets = assets
    }

    public var isEmpty: Bool { assets.isEmpty }

    public func add(_ asset: ImageAsset) {
        guard !assets.contains(where: { $0.url == asset.url }) else { return }
        assets.append(asset)
    }

    public func remove(url: URL) {
        assets.removeAll { $0.url == url }
    }

    /// Returns a random asset, avoiding `excluding` when at least one other
    /// asset is available (used so a tile's next image differs from its
    /// current one).
    public func randomAsset(excluding: URL?) -> ImageAsset? {
        guard !assets.isEmpty else { return nil }
        let candidates = assets.filter { $0.url != excluding }
        if let candidates = candidates.isEmpty ? nil : candidates {
            return candidates.randomElement()
        }
        return assets.randomElement()
    }
}
