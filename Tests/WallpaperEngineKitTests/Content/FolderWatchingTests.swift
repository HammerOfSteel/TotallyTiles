// Tests/WallpaperEngineKitTests/Content/FolderWatchingTests.swift
import XCTest
@testable import WallpaperEngineKit

final class FolderWatchingTests: XCTestCase {
    var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testWatcherFiresOnChangeWhenFileIsAdded() {
        let watcher = FolderWatcher(rootURL: tempDir) { _ in }
        let expectation = expectation(description: "onChange fired")
        var receivedNames: Set<String> = []
        let watcher2 = FolderWatcher(rootURL: tempDir) { assets in
            receivedNames = Set(assets.map { $0.url.lastPathComponent })
            expectation.fulfill()
        }
        watcher2.start()
        defer { watcher2.stop(); watcher.stop() }

        try? Data().write(to: tempDir.appendingPathComponent("new.jpg"))

        wait(for: [expectation], timeout: 5.0)
        XCTAssertTrue(receivedNames.contains("new.jpg"))
    }

    func testStopSetsIsWatchingFalse() {
        let watcher = FolderWatcher(rootURL: tempDir) { _ in }
        watcher.start()
        XCTAssertTrue(watcher.isWatching)
        watcher.stop()
        XCTAssertFalse(watcher.isWatching)
    }
}
