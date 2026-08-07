// Sources/WallpaperEngineKit/Layout/GridGeometry.swift
import Foundation
import CoreGraphics

/// Converts a LayoutPreset's fractional cells into concrete pixel rects for
/// a given screen size. Top-left origin in fractional space is converted to
/// AppKit's bottom-left-origin CGRect space.
public enum GridGeometry {
    public static func resolve(preset: LayoutPreset, screenSize: CGSize) -> [CGRect] {
        preset.cells.map { cell in
            let width = cell.width * screenSize.width
            let height = cell.height * screenSize.height
            let x = cell.x * screenSize.width
            let topY = cell.y * screenSize.height
            let y = screenSize.height - topY - height
            return CGRect(x: x, y: y, width: width, height: height)
        }
    }
}
