import XCTest
@testable import WallpaperEngineKit

final class VintagePrintsSettingsTests: XCTestCase {
    func testDefaultSceneDuration() {
        XCTAssertEqual(VintagePrintsSettings.default.sceneDurationSeconds, 15.0, accuracy: 0.01)
    }
}
