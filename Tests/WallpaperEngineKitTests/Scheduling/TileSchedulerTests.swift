// Tests/WallpaperEngineKitTests/Scheduling/TileSchedulerTests.swift
import XCTest
@testable import WallpaperEngineKit

final class FakeSchedulerTimer: SchedulerTimer {
    var invalidated = false
    func invalidate() { invalidated = true }
}

final class RecordingDelegate: TileSchedulerDelegate {
    var preloadedAssets: [(tileID: String, asset: ImageAsset)] = []
    var swappedAssets: [(tileID: String, asset: ImageAsset)] = []
    var preloadShouldSucceed = true

    func tileScheduler(_ scheduler: TileScheduler, tileID: String, shouldPreload asset: ImageAsset, completion: @escaping (Bool) -> Void) {
        preloadedAssets.append((tileID, asset))
        completion(preloadShouldSucceed)
    }

    func tileScheduler(_ scheduler: TileScheduler, tileID: String, shouldSwapTo asset: ImageAsset) {
        swappedAssets.append((tileID, asset))
    }
}

final class TileSchedulerTests: XCTestCase {
    func testStartSchedulesATimerPerTile() {
        let pool = ImagePool(assets: [ImageAsset(id: "1", url: URL(fileURLWithPath: "/tmp/a.jpg"))])
        let delegate = RecordingDelegate()
        var scheduledCallbacks: [() -> Void] = []
        let scheduler = TileScheduler(
            tileIDs: ["tile-0", "tile-1"],
            pool: pool,
            timing: .default,
            delegate: delegate,
            timerFactory: { _, callback in
                scheduledCallbacks.append(callback)
                return FakeSchedulerTimer()
            }
        )
        scheduler.start()
        XCTAssertEqual(scheduledCallbacks.count, 2)
    }

    func testTimerFiringPreloadsThenSwapsOnSuccess() {
        let asset = ImageAsset(id: "1", url: URL(fileURLWithPath: "/tmp/a.jpg"))
        let pool = ImagePool(assets: [asset])
        let delegate = RecordingDelegate()
        var scheduledCallbacks: [() -> Void] = []
        let scheduler = TileScheduler(
            tileIDs: ["tile-0"],
            pool: pool,
            timing: .default,
            delegate: delegate,
            timerFactory: { _, callback in
                scheduledCallbacks.append(callback)
                return FakeSchedulerTimer()
            }
        )
        scheduler.start()
        scheduledCallbacks[0]()

        XCTAssertEqual(delegate.preloadedAssets.count, 1)
        XCTAssertEqual(delegate.preloadedAssets[0].asset, asset)
        XCTAssertEqual(delegate.swappedAssets.count, 1)
        XCTAssertEqual(delegate.swappedAssets[0].asset, asset)
    }

    func testTimerFiringSkipsSwapWhenPreloadFails() {
        let asset = ImageAsset(id: "1", url: URL(fileURLWithPath: "/tmp/a.jpg"))
        let pool = ImagePool(assets: [asset])
        let delegate = RecordingDelegate()
        delegate.preloadShouldSucceed = false
        var scheduledCallbacks: [() -> Void] = []
        let scheduler = TileScheduler(
            tileIDs: ["tile-0"],
            pool: pool,
            timing: .default,
            delegate: delegate,
            timerFactory: { _, callback in
                scheduledCallbacks.append(callback)
                return FakeSchedulerTimer()
            }
        )
        scheduler.start()
        scheduledCallbacks[0]()

        XCTAssertEqual(delegate.preloadedAssets.count, 1)
        XCTAssertEqual(delegate.swappedAssets.count, 0)
    }

    func testStopInvalidatesAllTimers() {
        let pool = ImagePool(assets: [ImageAsset(id: "1", url: URL(fileURLWithPath: "/tmp/a.jpg"))])
        let delegate = RecordingDelegate()
        var fakeTimers: [FakeSchedulerTimer] = []
        let scheduler = TileScheduler(
            tileIDs: ["tile-0", "tile-1"],
            pool: pool,
            timing: .default,
            delegate: delegate,
            timerFactory: { _, _ in
                let timer = FakeSchedulerTimer()
                fakeTimers.append(timer)
                return timer
            }
        )
        scheduler.start()
        scheduler.stop()
        XCTAssertTrue(fakeTimers.allSatisfy(\.invalidated))
    }
}
