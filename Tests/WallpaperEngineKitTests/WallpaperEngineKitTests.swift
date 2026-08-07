// Tests/WallpaperEngineKitTests/WallpaperEngineKitTests.swift
import XCTest
@testable import WallpaperEngineKit

final class WallpaperEngineKitTests: XCTestCase {
    func testVersionIsSet() {
        XCTAssertEqual(WallpaperEngineKit.version, "0.1.0")
    }
}
