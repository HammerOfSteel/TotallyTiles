// Tests/WallpaperEngineKitTests/Content/CollectionTests.swift
import XCTest
@testable import WallpaperEngineKit

final class CollectionTests: XCTestCase {
    var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testMakeAndResolveBookmarkRoundTrips() throws {
        let bookmarkData = try CollectionBookmark.makeBookmarkData(for: tempDir)
        let resolved = CollectionBookmark.resolve(bookmarkData)
        XCTAssertNotNil(resolved)
        XCTAssertEqual(resolved?.url.standardizedFileURL, tempDir.standardizedFileURL)
        XCTAssertFalse(resolved?.isStale ?? true)
    }

    func testResolveReturnsNilForGarbageData() {
        let garbage = Data("not a bookmark".utf8)
        XCTAssertNil(CollectionBookmark.resolve(garbage))
    }

    func testCollectionRoundTripsThroughJSONCoding() throws {
        let bookmarkData = try CollectionBookmark.makeBookmarkData(for: tempDir)
        let collection = Collection(id: UUID(), name: "My Photos", bookmarkData: bookmarkData, isValid: true)
        let encoded = try JSONEncoder().encode(collection)
        let decoded = try JSONDecoder().decode(Collection.self, from: encoded)
        XCTAssertEqual(decoded, collection)
    }
}
