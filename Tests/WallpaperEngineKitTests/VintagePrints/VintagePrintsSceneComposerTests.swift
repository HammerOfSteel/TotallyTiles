// Tests/WallpaperEngineKitTests/VintagePrints/VintagePrintsSceneComposerTests.swift
import XCTest
@testable import WallpaperEngineKit

final class VintagePrintsSceneComposerTests: XCTestCase {
    func testMakeSceneReturnsEmptySceneWhenFewerThanTwoAssets() {
        XCTAssertEqual(VintagePrintsSceneComposer.makeScene(assetPool: []), VintagePrintsScene(prints: [], assetURLs: []))
        let one = [URL(fileURLWithPath: "/tmp/a.jpg")]
        XCTAssertEqual(VintagePrintsSceneComposer.makeScene(assetPool: one), VintagePrintsScene(prints: [], assetURLs: []))
    }

    func testMakeSceneHasExactlyOneFocalPrintLast() {
        let pool = (0..<12).map { URL(fileURLWithPath: "/tmp/\($0).jpg") }
        for _ in 0..<200 {
            let scene = VintagePrintsSceneComposer.makeScene(assetPool: pool)
            XCTAssertEqual(scene.prints.last?.isFocal, true)
            XCTAssertEqual(scene.prints.dropLast().filter(\.isFocal).count, 0)
            XCTAssertEqual(scene.prints.count, scene.assetURLs.count)
        }
    }

    func testMakeSceneBackgroundCountWithinRange() {
        let pool = (0..<20).map { URL(fileURLWithPath: "/tmp/\($0).jpg") }
        for _ in 0..<200 {
            let scene = VintagePrintsSceneComposer.makeScene(assetPool: pool)
            let backgroundCount = scene.prints.count - 1
            XCTAssertTrue(VintagePrintsSceneComposer.backgroundCountRange.contains(backgroundCount))
        }
    }

    func testMakeSceneCapsBackgroundCountToAvailablePool() {
        // Only 3 assets available: at most 2 can be background (leaving 1 for focal).
        let pool = (0..<3).map { URL(fileURLWithPath: "/tmp/\($0).jpg") }
        for _ in 0..<200 {
            let scene = VintagePrintsSceneComposer.makeScene(assetPool: pool)
            XCTAssertLessThanOrEqual(scene.prints.count - 1, 2)
            XCTAssertGreaterThanOrEqual(scene.prints.count, 2)
        }
    }

    func testMakeSceneUsesDistinctURLsWhenPoolIsLargeEnough() {
        let pool = (0..<20).map { URL(fileURLWithPath: "/tmp/\($0).jpg") }
        for _ in 0..<200 {
            let scene = VintagePrintsSceneComposer.makeScene(assetPool: pool)
            XCTAssertEqual(Set(scene.assetURLs).count, scene.assetURLs.count)
        }
    }

    func testBackgroundPlacementsStayWithinConfiguredRanges() {
        let pool = (0..<20).map { URL(fileURLWithPath: "/tmp/\($0).jpg") }
        for _ in 0..<200 {
            let scene = VintagePrintsSceneComposer.makeScene(assetPool: pool)
            for placement in scene.prints.dropLast() {
                XCTAssertTrue(VintagePrintsSceneComposer.backgroundCenterRange.contains(placement.centerXFraction))
                XCTAssertTrue(VintagePrintsSceneComposer.backgroundCenterRange.contains(placement.centerYFraction))
                XCTAssertTrue(VintagePrintsSceneComposer.backgroundWidthFractionRange.contains(placement.widthFraction))
                XCTAssertTrue(VintagePrintsSceneComposer.backgroundRotationRangeDegrees.contains(placement.rotationDegrees))
            }
        }
    }

    func testFocalPlacementStaysWithinConfiguredRanges() {
        let pool = (0..<20).map { URL(fileURLWithPath: "/tmp/\($0).jpg") }
        for _ in 0..<200 {
            let scene = VintagePrintsSceneComposer.makeScene(assetPool: pool)
            guard let focal = scene.prints.last else { XCTFail("expected a focal print"); continue }
            XCTAssertTrue(VintagePrintsSceneComposer.focalCenterRange.contains(focal.centerXFraction))
            XCTAssertTrue(VintagePrintsSceneComposer.focalCenterRange.contains(focal.centerYFraction))
            XCTAssertTrue(VintagePrintsSceneComposer.focalWidthFractionRange.contains(focal.widthFraction))
            XCTAssertTrue(VintagePrintsSceneComposer.focalRotationRangeDegrees.contains(focal.rotationDegrees))
        }
    }

    func testRandomFocalMotionStaysWithinConfiguredRanges() {
        for _ in 0..<200 {
            let motion = VintagePrintsSceneComposer.randomFocalMotion()
            XCTAssertTrue(VintagePrintsSceneComposer.focalEndScaleRange.contains(motion.endScale))
            XCTAssertTrue(VintagePrintsSceneComposer.focalRotationDriftRangeDegrees.contains(motion.rotationDriftDegrees))
        }
    }

    func testRandomCameraMotionStaysWithinConfiguredRangesAndEitherZoomsInOrOut() {
        var sawZoomIn = false
        var sawZoomOut = false
        for _ in 0..<200 {
            let motion = VintagePrintsSceneComposer.randomCameraMotion()
            XCTAssertTrue(VintagePrintsSceneComposer.cameraRotationDriftRangeDegrees.contains(motion.endRotationDegrees))
            XCTAssertEqual(motion.startRotationDegrees, 0)
            if motion.startScale == 1.0 {
                sawZoomIn = true
                XCTAssertTrue(VintagePrintsSceneComposer.cameraZoomedScaleRange.contains(motion.endScale))
            } else {
                sawZoomOut = true
                XCTAssertEqual(motion.endScale, 1.0)
                XCTAssertTrue(VintagePrintsSceneComposer.cameraZoomedScaleRange.contains(motion.startScale))
            }
        }
        XCTAssertTrue(sawZoomIn)
        XCTAssertTrue(sawZoomOut)
    }
}
