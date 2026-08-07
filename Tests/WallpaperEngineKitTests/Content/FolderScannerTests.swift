// Tests/WallpaperEngineKitTests/Content/FolderScannerTests.swift
import XCTest
@testable import WallpaperEngineKit

final class FolderScannerTests: XCTestCase {
    var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    private func touch(_ relativePath: String) throws {
        let url = tempDir.appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: url)
    }

    func testScanFindsSupportedImageTypesRecursively() throws {
        try touch("a.jpg")
        try touch("nested/b.PNG")
        try touch("nested/deeper/c.heic")
        try touch("notes.txt")

        let assets = FolderScanner.scan(rootURL: tempDir)
        let names = Set(assets.map { $0.url.lastPathComponent })
        XCTAssertEqual(names, ["a.jpg", "b.PNG", "c.heic"])
    }

    func testScanReturnsEmptyForEmptyDirectory() {
        let assets = FolderScanner.scan(rootURL: tempDir)
        XCTAssertTrue(assets.isEmpty)
    }

    func testScanExcludesDirectoriesNamedLikeImages() throws {
        try FileManager.default.createDirectory(
            at: tempDir.appendingPathComponent("fake.jpg"),
            withIntermediateDirectories: true
        )
        try touch("real.jpg")

        let assets = FolderScanner.scan(rootURL: tempDir)
        let names = Set(assets.map { $0.url.lastPathComponent })
        XCTAssertEqual(names, ["real.jpg"])
        XCTAssertFalse(names.contains("fake.jpg"))
    }
}
