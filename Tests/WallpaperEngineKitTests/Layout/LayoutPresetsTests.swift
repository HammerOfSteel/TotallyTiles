// Tests/WallpaperEngineKitTests/Layout/LayoutPresetsTests.swift
import XCTest
@testable import WallpaperEngineKit

final class LayoutPresetsTests: XCTestCase {
    func testAllPresetsAreNonEmptyAndCoverTheFullArea() {
        for preset in LayoutPresets.all {
            XCTAssertFalse(preset.cells.isEmpty, "\(preset.id) has no cells")
            let totalArea = preset.cells.reduce(0.0) { $0 + $1.width * $1.height }
            XCTAssertEqual(totalArea, 1.0, accuracy: 0.02, "\(preset.id) does not cover the full area")
        }
    }

    func testClassicMasonryHasEightTiles() {
        XCTAssertEqual(LayoutPresets.classicMasonry.cells.count, 8)
    }

    func testAllContainsFivePresetsInOrder() {
        let ids = LayoutPresets.all.map(\.id)
        XCTAssertEqual(ids, ["classic-masonry", "uniform-grid", "columns", "asymmetric-grid", "hero-thumbnails"])
    }
}
