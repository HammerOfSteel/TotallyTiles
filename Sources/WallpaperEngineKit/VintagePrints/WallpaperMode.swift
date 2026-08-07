import Foundation

/// The top-level rendering mode for the desktop wallpaper: the existing
/// per-tile masonry grid, or the full-screen Vintage Prints scattered-photo
/// scene.
public enum WallpaperMode: String, Codable, CaseIterable {
    case masonryGrid
    case vintagePrints
}
