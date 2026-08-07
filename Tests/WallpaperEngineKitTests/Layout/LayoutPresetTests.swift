import XCTest
@testable import WallpaperEngineKit

final class LayoutPresetTests: XCTestCase {
    func testGridCellFractionalBoundsAreValid() {
        let cell = GridCell(x: 0.0, y: 0.0, width: 0.5, height: 0.5)
        XCTAssertEqual(cell.x + cell.width, 0.5, accuracy: 0.0001)
        XCTAssertEqual(cell.y + cell.height, 0.5, accuracy: 0.0001)
    }

    func testLayoutPresetHoldsCells() {
        let preset = LayoutPreset(
            id: "test-preset",
            name: "Test Preset",
            cells: [GridCell(x: 0, y: 0, width: 1, height: 1)]
        )
        XCTAssertEqual(preset.cells.count, 1)
        XCTAssertEqual(preset.id, "test-preset")
    }
}
