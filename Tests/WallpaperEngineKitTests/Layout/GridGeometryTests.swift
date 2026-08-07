// Tests/WallpaperEngineKitTests/Layout/GridGeometryTests.swift
import XCTest
@testable import WallpaperEngineKit

final class GridGeometryTests: XCTestCase {
    func testResolveScalesFractionalCellToScreenSize() {
        let preset = LayoutPreset(
            id: "half", name: "Half",
            cells: [GridCell(x: 0.0, y: 0.0, width: 0.5, height: 0.5)]
        )
        let rects = GridGeometry.resolve(preset: preset, screenSize: CGSize(width: 2000, height: 1000))
        XCTAssertEqual(rects.count, 1)
        XCTAssertEqual(rects[0], CGRect(x: 0, y: 500, width: 1000, height: 500))
    }

    func testResolvePreservesCellOrder() {
        let preset = LayoutPreset(
            id: "two", name: "Two",
            cells: [
                GridCell(x: 0.0, y: 0.0, width: 0.5, height: 1.0),
                GridCell(x: 0.5, y: 0.0, width: 0.5, height: 1.0)
            ]
        )
        let rects = GridGeometry.resolve(preset: preset, screenSize: CGSize(width: 1000, height: 1000))
        XCTAssertEqual(rects[0].origin.x, 0)
        XCTAssertEqual(rects[1].origin.x, 500)
    }
}
