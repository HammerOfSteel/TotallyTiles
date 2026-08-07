// Tests/WallpaperEngineKitTests/Layout/AutoMasonryPackerTests.swift
import XCTest
@testable import WallpaperEngineKit

final class AutoMasonryPackerTests: XCTestCase {
    func testPackAssignsACellToEveryItem() {
        let items = [
            AspectRatioItem(id: "a", aspectRatio: 1.0),
            AspectRatioItem(id: "b", aspectRatio: 1.5),
            AspectRatioItem(id: "c", aspectRatio: 0.75),
            AspectRatioItem(id: "d", aspectRatio: 2.0)
        ]
        let cells = AutoMasonryPacker.pack(items: items, columnCount: 2)
        XCTAssertEqual(cells.count, 4)
        for item in items {
            XCTAssertNotNil(cells[item.id])
        }
    }

    func testPackDistributesItemsAcrossColumnsEvenly() {
        let items = (0..<6).map { AspectRatioItem(id: "item-\($0)", aspectRatio: 1.0) }
        let cells = AutoMasonryPacker.pack(items: items, columnCount: 3)
        let uniqueXOrigins = Set(cells.values.map { ($0.x * 1000).rounded() })
        XCTAssertEqual(uniqueXOrigins.count, 3, "expected items spread across exactly 3 columns")
    }

    func testPackedCellsStayWithinUnitSquare() {
        let items = (0..<10).map { AspectRatioItem(id: "item-\($0)", aspectRatio: Double($0 % 3 + 1) * 0.5) }
        let cells = AutoMasonryPacker.pack(items: items, columnCount: 4)
        for cell in cells.values {
            XCTAssertGreaterThanOrEqual(cell.x, 0.0)
            XCTAssertLessThanOrEqual(cell.x + cell.width, 1.0001)
            XCTAssertGreaterThanOrEqual(cell.y, 0.0)
        }
    }
}
