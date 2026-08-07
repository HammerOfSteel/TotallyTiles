// Tests/WallpaperEngineKitTests/Content/ImagePoolTests.swift
import XCTest
@testable import WallpaperEngineKit

final class ImagePoolTests: XCTestCase {
    func testAddedAssetAppearsInPool() {
        let pool = ImagePool()
        let asset = ImageAsset(id: "1", url: URL(fileURLWithPath: "/tmp/a.jpg"))
        pool.add(asset)
        XCTAssertEqual(pool.assets, [asset])
        XCTAssertFalse(pool.isEmpty)
    }

    func testRemoveByURLDropsMatchingAsset() {
        let pool = ImagePool()
        let url = URL(fileURLWithPath: "/tmp/a.jpg")
        pool.add(ImageAsset(id: "1", url: url))
        pool.remove(url: url)
        XCTAssertTrue(pool.isEmpty)
    }

    func testRandomAssetExcludesGivenURL() {
        let pool = ImagePool()
        let urlA = URL(fileURLWithPath: "/tmp/a.jpg")
        let urlB = URL(fileURLWithPath: "/tmp/b.jpg")
        pool.add(ImageAsset(id: "1", url: urlA))
        pool.add(ImageAsset(id: "2", url: urlB))
        for _ in 0..<20 {
            let picked = pool.randomAsset(excluding: urlA)
            XCTAssertEqual(picked?.url, urlB)
        }
    }

    func testRandomAssetReturnsNilWhenEmpty() {
        let pool = ImagePool()
        XCTAssertNil(pool.randomAsset(excluding: nil))
    }
}
