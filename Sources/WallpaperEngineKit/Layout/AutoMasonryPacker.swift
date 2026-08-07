// Sources/WallpaperEngineKit/Layout/AutoMasonryPacker.swift
import Foundation

/// An image's identity and aspect ratio (width / height), used as packing
/// input so the auto-masonry layout reflects real image proportions.
public struct AspectRatioItem: Equatable {
    public let id: String
    public let aspectRatio: Double

    public init(id: String, aspectRatio: Double) {
        self.id = id
        self.aspectRatio = aspectRatio
    }
}

/// Packs items into a Pinterest-style column layout: each item is assigned to
/// whichever column currently has the least accumulated height, using the
/// item's own aspect ratio to size its cell width equally per-column and
/// height proportionally to preserve aspect ratio. Results are normalized so
/// the tallest column reaches height 1.0.
public enum AutoMasonryPacker {
    public static func pack(items: [AspectRatioItem], columnCount: Int) -> [String: GridCell] {
        guard columnCount > 0, !items.isEmpty else { return [:] }

        let columnWidth = 1.0 / Double(columnCount)
        var columnHeights = [Double](repeating: 0, count: columnCount)
        var placements: [(id: String, column: Int, y: Double, height: Double)] = []

        for item in items {
            let targetColumn = columnHeights.indices.min { columnHeights[$0] < columnHeights[$1] } ?? 0
            let aspectRatio = item.aspectRatio > 0 ? item.aspectRatio : 1.0
            let height = columnWidth / aspectRatio
            placements.append((id: item.id, column: targetColumn, y: columnHeights[targetColumn], height: height))
            columnHeights[targetColumn] += height
        }

        let tallestColumn = columnHeights.max() ?? 1.0
        let normalizer = tallestColumn > 0 ? 1.0 / tallestColumn : 1.0

        var result: [String: GridCell] = [:]
        for placement in placements {
            result[placement.id] = GridCell(
                x: Double(placement.column) * columnWidth,
                y: placement.y * normalizer,
                width: columnWidth,
                height: placement.height * normalizer
            )
        }
        return result
    }
}
