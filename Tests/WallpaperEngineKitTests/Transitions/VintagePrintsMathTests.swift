import XCTest
@testable import WallpaperEngineKit

final class VintagePrintsMathTests: XCTestCase {
    func testRandomTiltStaysWithinRange() {
        let range = -6.0...6.0
        for _ in 0..<200 {
            let tilt = VintagePrintsMath.randomTiltDegrees(range: range)
            XCTAssertTrue(range.contains(tilt))
        }
    }

    func testDefaultTiltRangeMatchesDesignSpec() {
        XCTAssertEqual(VintagePrintsMath.defaultTiltRangeDegrees, -6...6)
    }

    func testPeekOffsetScalesWithTileSizeAndFraction() {
        let size = CGSize(width: 200, height: 100)
        let offset = VintagePrintsMath.peekOffset(tileSize: size, fraction: 0.1)
        XCTAssertEqual(offset.x, 20, accuracy: 0.001)
        XCTAssertEqual(offset.y, -10, accuracy: 0.001)
    }

    func testPeekOffsetUsesDefaultFractionWhenOmitted() {
        let size = CGSize(width: 100, height: 100)
        let offset = VintagePrintsMath.peekOffset(tileSize: size)
        XCTAssertEqual(offset.x, size.width * VintagePrintsMath.defaultPeekOffsetFraction, accuracy: 0.001)
    }
}
