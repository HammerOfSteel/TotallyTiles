// Tests/WallpaperEngineKitTests/Settings/SettingsStoreTests.swift
import XCTest
@testable import WallpaperEngineKit

final class SettingsStoreTests: XCTestCase {
    var tempFileURL: URL!

    override func setUpWithError() throws {
        tempFileURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempFileURL)
    }

    func testInitWithMissingFileUsesDefaults() {
        let store = SettingsStore(fileURL: tempFileURL)
        XCTAssertEqual(store.settings, PersistedSettings.default)
    }

    func testUpdateMutatesInMemorySettings() {
        let store = SettingsStore(fileURL: tempFileURL)
        store.update { $0.activeLayoutPresetID = "uniform-grid" }
        XCTAssertEqual(store.settings.activeLayoutPresetID, "uniform-grid")
    }

    func testSaveThenReloadRoundTrips() throws {
        let store = SettingsStore(fileURL: tempFileURL)
        store.update {
            $0.activeLayoutPresetID = "columns"
            $0.transitionStyle = .slide
            $0.pauseOnBattery = false
        }
        try store.save()

        let reloadedStore = SettingsStore(fileURL: tempFileURL)
        XCTAssertEqual(reloadedStore.settings.activeLayoutPresetID, "columns")
        XCTAssertEqual(reloadedStore.settings.transitionStyle, .slide)
        XCTAssertFalse(reloadedStore.settings.pauseOnBattery)
    }

    func testWallpaperModeDefaultsToMasonryGridAndRoundTrips() throws {
        let store = SettingsStore(fileURL: tempFileURL)
        XCTAssertEqual(store.settings.wallpaperMode, .masonryGrid)

        store.update { $0.wallpaperMode = .vintagePrints }
        try store.save()

        let reloadedStore = SettingsStore(fileURL: tempFileURL)
        XCTAssertEqual(reloadedStore.settings.wallpaperMode, .vintagePrints)
    }

    func testVintagePrintsSettingsDefaultsAndRoundTrips() throws {
        let store = SettingsStore(fileURL: tempFileURL)
        XCTAssertEqual(store.settings.vintagePrints, VintagePrintsSettings.default)

        store.update { $0.vintagePrints.sceneDurationSeconds = 30.0 }
        try store.save()

        let reloadedStore = SettingsStore(fileURL: tempFileURL)
        XCTAssertEqual(reloadedStore.settings.vintagePrints.sceneDurationSeconds, 30.0, accuracy: 0.01)
    }
}
