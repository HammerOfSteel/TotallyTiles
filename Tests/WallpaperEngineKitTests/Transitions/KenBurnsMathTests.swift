import XCTest
@testable import WallpaperEngineKit

final class KenBurnsMathTests: XCTestCase {
    func testRandomPanZoomStaysWithinScaleRange() {
        let range: ClosedRange<CGFloat> = 1.0...1.2
        for _ in 0..<200 {
            let keyframe = KenBurnsMath.randomPanZoom(scaleRange: range, maxPanFraction: 0.1)
            XCTAssertTrue(range.contains(keyframe.startScale))
            XCTAssertTrue(range.contains(keyframe.endScale))
        }
    }

    func testRandomPanZoomStaysWithinPanFraction() {
        let maxPan: CGFloat = 0.05
        for _ in 0..<200 {
            let keyframe = KenBurnsMath.randomPanZoom(scaleRange: 1.0...1.0, maxPanFraction: maxPan)
            XCTAssertLessThanOrEqual(abs(keyframe.startOffsetFraction.dx), maxPan)
            XCTAssertLessThanOrEqual(abs(keyframe.startOffsetFraction.dy), maxPan)
            XCTAssertLessThanOrEqual(abs(keyframe.endOffsetFraction.dx), maxPan)
            XCTAssertLessThanOrEqual(abs(keyframe.endOffsetFraction.dy), maxPan)
        }
    }

    func testDefaultsMatchDesignSpecValues() {
        XCTAssertEqual(KenBurnsMath.defaultScaleRange, 1.0...1.12)
        XCTAssertEqual(KenBurnsMath.defaultMaxPanFraction, 0.06, accuracy: 0.001)
    }

    func testEffectiveMaxSwapIntervalScalesWithSpeedMultiplier() {
        var settings = TimingSettings.default
        settings.animationSpeedMultiplier = 2.0
        XCTAssertEqual(settings.effectiveMaxSwapInterval(), settings.swapIntervalMaxSeconds / 2.0, accuracy: 0.001)
    }
}
