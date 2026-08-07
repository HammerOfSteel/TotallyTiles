// Sources/WallpaperEngineKit/Layout/LayoutPresets.swift
import Foundation

/// Built-in layout presets shipped with v1, each a set of fractional GridCells
/// that always sums to full 1.0 x 1.0 coverage.
public enum LayoutPresets {
    /// The 8-tile asymmetric layout from tomes_towers_and_transmutation's
    /// MainMenu.ts TILE_POSITIONS, re-expressed as fractional cells: tall
    /// left/right tiles, wide mid/bottom tiles.
    public static let classicMasonry = LayoutPreset(
        id: "classic-masonry",
        name: "Classic Masonry",
        cells: [
            GridCell(x: 0.00, y: 0.00, width: 0.22, height: 0.55),
            GridCell(x: 0.00, y: 0.55, width: 0.22, height: 0.45),
            GridCell(x: 0.22, y: 0.00, width: 0.34, height: 0.32),
            GridCell(x: 0.56, y: 0.00, width: 0.22, height: 0.32),
            GridCell(x: 0.22, y: 0.32, width: 0.56, height: 0.40),
            GridCell(x: 0.78, y: 0.00, width: 0.22, height: 0.72),
            GridCell(x: 0.22, y: 0.72, width: 0.36, height: 0.28),
            GridCell(x: 0.58, y: 0.72, width: 0.42, height: 0.28)
        ]
    )

    /// Even 4x3 grid, tile count fixed at 12 for v1 (configurable count is a
    /// future enhancement, not required by the v1 spec).
    public static let uniformGrid: LayoutPreset = {
        let columns = 4
        let rows = 3
        var cells: [GridCell] = []
        for row in 0..<rows {
            for col in 0..<columns {
                cells.append(GridCell(
                    x: Double(col) / Double(columns),
                    y: Double(row) / Double(rows),
                    width: 1.0 / Double(columns),
                    height: 1.0 / Double(rows)
                ))
            }
        }
        return LayoutPreset(id: "uniform-grid", name: "Uniform Grid", cells: cells)
    }()

    /// 4 vertical strips, each split into 3 stacked tiles.
    public static let columns: LayoutPreset = {
        let columnCount = 4
        let tilesPerColumn = 3
        var cells: [GridCell] = []
        for col in 0..<columnCount {
            for row in 0..<tilesPerColumn {
                cells.append(GridCell(
                    x: Double(col) / Double(columnCount),
                    y: Double(row) / Double(tilesPerColumn),
                    width: 1.0 / Double(columnCount),
                    height: 1.0 / Double(tilesPerColumn)
                ))
            }
        }
        return LayoutPreset(id: "columns", name: "Columns", cells: cells)
    }()

    /// Fewer, larger tiles for a bolder look: a 2x2 grid.
    public static let asymmetricGrid = LayoutPreset(
        id: "asymmetric-grid",
        name: "Asymmetric Grid",
        cells: [
            GridCell(x: 0.00, y: 0.00, width: 0.65, height: 0.60),
            GridCell(x: 0.65, y: 0.00, width: 0.35, height: 0.60),
            GridCell(x: 0.00, y: 0.60, width: 0.35, height: 0.40),
            GridCell(x: 0.35, y: 0.60, width: 0.65, height: 0.40)
        ]
    )

    /// One large focal tile plus a strip of four small thumbnail tiles.
    public static let heroAndThumbnails = LayoutPreset(
        id: "hero-thumbnails",
        name: "Hero + Thumbnails",
        cells: [
            GridCell(x: 0.00, y: 0.00, width: 0.75, height: 1.00),
            GridCell(x: 0.75, y: 0.00, width: 0.25, height: 0.25),
            GridCell(x: 0.75, y: 0.25, width: 0.25, height: 0.25),
            GridCell(x: 0.75, y: 0.50, width: 0.25, height: 0.25),
            GridCell(x: 0.75, y: 0.75, width: 0.25, height: 0.25)
        ]
    )

    public static let all: [LayoutPreset] = [
        classicMasonry, uniformGrid, columns, asymmetricGrid, heroAndThumbnails
    ]
}
